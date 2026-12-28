import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:injectable/injectable.dart';
import 'package:ziggle/app/modules/core/data/dio/status_code.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/event_type.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_reaction_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_cubit.dart';

part 'notice_bloc.freezed.dart';

@injectable
class NoticeBloc extends Bloc<NoticeEvent, NoticeState> {
  final NoticeRepository _repository;
  final AnalyticsRepository _analyticsRepository;
  late final StreamSubscription<V5BookmarkChange> _bookmarkSub;
  late final StreamSubscription<V5ReactionChange> _reactionSub;
  bool _savingBookmark = false;
  bool? _bookmarkOverride;
  List<NoticeReactionEntity>? _reactionsOverride;
  int _reactionSeq = 0;

  /// Reactions the server last confirmed while changes are still pending.
  List<NoticeReactionEntity>? _savedReactions;
  Future<void> _reactionQueue = Future<void>.value();
  int _fullSeq = 0;

  NoticeEntity _applyOverrides(NoticeEntity notice) {
    if (_bookmarkOverride == null && _reactionsOverride == null) return notice;
    return notice.copyWith(
      isBookmarked: _bookmarkOverride,
      reactions: _reactionsOverride,
    );
  }

  /// [initial] makes the bloc start as loaded with a notice the caller
  /// already has (e.g. from the feed), so the detail page can be built in
  /// the very first frame of its route transition instead of a frame later.
  NoticeBloc(
    this._repository,
    this._analyticsRepository, {
    @ignoreParam NoticeEntity? initial,
  }) : super(initial == null ? const _Initial() : _Loaded(initial)) {
    _bookmarkSub = V5FeedCubit.bookmarkChanges.listen((change) {
      if (change.source == this || state.entity?.id != change.id || isClosed) {
        return;
      }
      add(NoticeEvent.setBookmark(change.bookmarked));
    });
    _reactionSub = V5FeedCubit.reactionChanges.listen((change) {
      if (change.source == this || state.entity?.id != change.id || isClosed) {
        return;
      }
      add(NoticeEvent.syncReactions(change.reactions));
    });
    on<_Load>((event, emit) async {
      final hasPreview =
          event.entity.titles.isNotEmpty || event.entity.contents.isNotEmpty;
      try {
        if (hasPreview && state is! _Error) {
          emit(_Loaded(_applyOverrides(event.entity)));
        } else {
          emit(const _Initial());
        }
        final loaded = await _repository.getNotice(
          event.entity.id,
          isViewed: true,
        );
        _emitSingle(emit, loaded);
      } catch (e) {
        // A full load started meanwhile and reports its own result.
        if (state case _Initial() || _Loaded(full: FullNotice.notLoaded)) {
          emit(NoticeState.error(e.toString(), statusCode: e.statusCode));
        }
      }
    });
    on<_SendNotification>((event, emit) async {
      final current = state.entity;
      if (current == null) return;
      final previousFull = state._full ?? FullNotice.notLoaded;
      try {
        emit(
          _Loading(
            current.copyWith(publishedAt: DateTime.now()),
            full: previousFull,
          ),
        );
        _analyticsRepository.logEvent(
          EventType.action,
          AnalyticsEvent.noticeSendNotification(current.id),
        );
        final sent = _applyOverrides(
          await _repository.sendNotification(current.id),
        );
        if (state.isDeleted) return;
        final latest = state.entity ?? current;
        final full = state._full ?? previousFull;
        final merged = full == FullNotice.loaded
            ? _applyOverrides(latest.copyWith(publishedAt: sent.publishedAt))
            : sent;
        V5FeedCubit.notifyUpdated(merged);
        emit(_Loaded(merged, full: full));
      } catch (e) {
        if (state.isDeleted) return;
        final latest = state.entity ?? current;
        final full = state._full ?? previousFull;
        final restored = _applyOverrides(
          latest.copyWith(publishedAt: current.publishedAt),
        );
        emit(
          NoticeState.error(
            e.toString(),
            statusCode: e.statusCode,
            entity: restored,
          ),
        );
        emit(_Loaded(restored, full: full));
      }
    });
    on<_Delete>((event, emit) async {
      final current = state.entity;
      if (current == null) return;
      final previousFull = state._full ?? FullNotice.notLoaded;
      try {
        emit(_Loading(current, full: previousFull));
        _analyticsRepository.logEvent(
          EventType.action,
          AnalyticsEvent.noticeDelete(current.id),
        );
        await _repository.deleteNotice(current.id);
        V5FeedCubit.notifyDeleted(current.id);
        emit(const _Deleted());
      } catch (e) {
        final restored = _applyOverrides(state.entity ?? current);
        final full = state._full ?? previousFull;
        emit(
          NoticeState.error(
            e.toString(),
            statusCode: e.statusCode,
            entity: restored,
          ),
        );
        emit(_Loaded(restored, full: full));
      }
    });
    on<_AddReaction>(
      (event, emit) => _changeReaction(event.reaction, emit, add: true),
    );
    on<_RemoveReaction>(
      (event, emit) => _changeReaction(event.reaction, emit, add: false),
    );
    on<_GetFull>((event, emit) async {
      final current = state.entity;
      if (current == null) return;
      final seq = ++_fullSeq;
      try {
        emit(_Loading(current));
        final loaded = await _repository.getNotice(
          current.id,
          getAllLanguages: true,
        );
        if (seq != _fullSeq) return;
        final notice = _applyOverrides(loaded);
        V5FeedCubit.notifyUpdated(notice);
        emit(_Loaded(notice, full: FullNotice.loaded));
      } catch (e) {
        if (seq != _fullSeq) return;
        final entity = state.entity ?? current;
        emit(
          NoticeState.error(
            e.toString(),
            statusCode: e.statusCode,
            entity: entity,
          ),
        );
        emit(_Loaded(entity, full: FullNotice.failed));
      }
    });
    on<_Edited>((event, emit) {
      _fullSeq++;
      emit(_Loaded(_applyOverrides(event.notice), full: FullNotice.loaded));
    });
    on<_SetBookmark>((event, emit) {
      final entity = state.entity;
      if (entity == null) return;
      _bookmarkOverride = event.bookmarked;
      emit(state.withEntity(entity.copyWith(isBookmarked: event.bookmarked)));
    });
    on<_SyncReactions>((event, emit) {
      final entity = state.entity;
      if (entity == null) return;
      _reactionsOverride = event.reactions;
      emit(state.withEntity(entity.copyWith(reactions: event.reactions)));
    });
  }

  /// Shows a notice loaded in one language, unless every language is already
  /// there: the response would take the others away from an open editor.
  void _emitSingle(Emitter<NoticeState> emit, NoticeEntity notice) {
    if (state.isFull || state.isDeleted) return;
    emit(state.withEntity(_applyOverrides(notice)));
  }

  Future<void> _changeReaction(
    NoticeReaction reaction,
    Emitter<NoticeState> emit, {
    required bool add,
  }) async {
    final current = state.entity;
    if (current == null) return;
    final seq = ++_reactionSeq;
    _savedReactions ??= current.reactions;
    final optimistic = add
        ? current.addReaction(reaction)
        : current.removeReaction(reaction);
    _reactionsOverride = optimistic.reactions;
    emit(state.withEntity(optimistic));
    V5FeedCubit.notifyReactions(current.id, optimistic.reactions, source: this);

    final previous = _reactionQueue;
    final gate = Completer<void>();
    _reactionQueue = gate.future;
    await previous;

    final NoticeEntity saved;
    try {
      saved = add
          ? await _repository.addReaction(current.id, reaction.emoji)
          : await _repository.removeReaction(current.id, reaction.emoji);
    } catch (error) {
      gate.complete();
      if (seq != _reactionSeq) return;
      final previousReactions = _savedReactions!;
      _savedReactions = null;
      _reactionsOverride = previousReactions;
      V5FeedCubit.notifyReactions(current.id, previousReactions, source: this);
      final restored = (state.entity ?? current).copyWith(
        reactions: previousReactions,
      );
      final next = state.withEntity(restored);
      emit(
        NoticeState.error(
          error.toString(),
          statusCode: error.statusCode,
          entity: restored,
        ),
      );
      emit(next);
      return;
    }
    gate.complete();
    if (seq != _reactionSeq) {
      _savedReactions = saved.reactions;
      return;
    }

    _savedReactions = null;
    _reactionsOverride = saved.reactions;
    V5FeedCubit.notifyReactions(current.id, saved.reactions, source: this);
    emit(state.withEntity(_applyOverrides(state.entity ?? current)));
    if (state.isFull) return;
    try {
      final refreshed = await _repository.getNotice(current.id);
      if (seq != _reactionSeq) return;
      _emitSingle(emit, refreshed);
    } catch (_) {
      // The reaction is already saved. Keep the confirmed state on refresh failure.
    }
  }

  @override
  Future<void> close() async {
    await _bookmarkSub.cancel();
    await _reactionSub.cancel();
    return super.close();
  }

  Future<void> toggleBookmark() async {
    final entity = state.entity;
    if (entity == null || _savingBookmark) return;
    final saved = !entity.isBookmarked;
    _savingBookmark = true;
    try {
      await _repository.setBookmark(entity.id, saved);
      V5FeedCubit.notifyBookmark(entity.id, saved, source: this);
      if (!isClosed) {
        add(NoticeEvent.setBookmark(saved));
      }
    } finally {
      _savingBookmark = false;
    }
  }
}

@freezed
sealed class NoticeEvent with _$NoticeEvent {
  const factory NoticeEvent.load(NoticeEntity entity) = _Load;
  const factory NoticeEvent.sendNotification() = _SendNotification;
  const factory NoticeEvent.delete() = _Delete;
  const factory NoticeEvent.addReaction(NoticeReaction reaction) = _AddReaction;
  const factory NoticeEvent.removeReaction(NoticeReaction reaction) =
      _RemoveReaction;
  const factory NoticeEvent.getFull() = _GetFull;

  /// The notice was edited and [notice] is its latest version in all languages.
  const factory NoticeEvent.edited(NoticeEntity notice) = _Edited;
  const factory NoticeEvent.setBookmark(bool bookmarked) = _SetBookmark;
  const factory NoticeEvent.syncReactions(
    List<NoticeReactionEntity> reactions,
  ) = _SyncReactions;
}

/// Whether every language of the notice is loaded. Editing needs all of them.
enum FullNotice { notLoaded, failed, loaded }

@freezed
sealed class NoticeState with _$NoticeState {
  const NoticeState._();
  const factory NoticeState.initial() = _Initial;
  const factory NoticeState.loaded(
    NoticeEntity entity, {
    @Default(FullNotice.notLoaded) FullNotice full,
  }) = _Loaded;
  const factory NoticeState.loading(
    NoticeEntity entity, {
    @Default(FullNotice.notLoaded) FullNotice full,
  }) = _Loading;
  const factory NoticeState.deleted() = _Deleted;
  const factory NoticeState.error(
    String message, {
    int? statusCode,
    NoticeEntity? entity,
  }) = _Error;

  NoticeEntity? get entity => mapOrNull(
    loaded: (state) => state.entity,
    loading: (state) => state.entity,
    error: (state) => state.entity,
  );
  bool get isLoaded => this is _Loaded;
  bool get isFull => _full == FullNotice.loaded;
  bool get isFullFailed => _full == FullNotice.failed;
  FullNotice? get _full => mapOrNull(
    loaded: (state) => state.full,
    loading: (state) => state.full,
  );

  /// The same state showing [entity].
  NoticeState withEntity(NoticeEntity entity) => maybeMap(
    loaded: (state) => state.copyWith(entity: entity),
    loading: (state) => state.copyWith(entity: entity),
    orElse: () => _Loaded(entity),
  );
  bool get isDeleted => this is _Deleted;
}
