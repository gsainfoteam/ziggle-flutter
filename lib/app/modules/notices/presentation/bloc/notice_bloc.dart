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
      try {
        emit(_Loaded(_applyOverrides(event.entity)));
        final loaded = await _repository.getNotice(
          event.entity.id,
          isViewed: true,
        );
        emit(_Loaded(_applyOverrides(loaded)));
      } catch (e) {
        emit(NoticeState.error(e.toString(), statusCode: e.statusCode));
      }
    });
    on<_SendNotification>((event, emit) async {
      final current = state.entity;
      if (current == null) return;
      try {
        emit(_Loading(current.copyWith(publishedAt: DateTime.now())));
        _analyticsRepository.logEvent(
          EventType.action,
          AnalyticsEvent.noticeSendNotification(current.id),
        );
        final entity = _applyOverrides(
          await _repository.sendNotification(current.id),
        );
        V5FeedCubit.notifyUpdated(entity);
        emit(_Loaded(entity));
      } catch (e) {
        emit(
          NoticeState.error(
            e.toString(),
            statusCode: e.statusCode,
            entity: current,
          ),
        );
        emit(_Loaded(current));
      }
    });
    on<_Delete>((event, emit) async {
      final current = state.entity;
      if (current == null) return;
      try {
        emit(_Loading(current));
        _analyticsRepository.logEvent(
          EventType.action,
          AnalyticsEvent.noticeDelete(current.id),
        );
        await _repository.deleteNotice(current.id);
        V5FeedCubit.notifyDeleted(current.id);
        emit(const _Deleted());
      } catch (e) {
        emit(
          NoticeState.error(
            e.toString(),
            statusCode: e.statusCode,
            entity: current,
          ),
        );
        emit(_Loaded(current));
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
      try {
        emit(_Loading(current));
        final notice = _applyOverrides(
          await _repository.getNotice(current.id, getAllLanguages: true),
        );
        V5FeedCubit.notifyUpdated(notice);
        emit(_Loaded(notice));
      } catch (e) {
        // Stay in the error state: [current] may lack some languages.
        emit(
          NoticeState.error(
            e.toString(),
            statusCode: e.statusCode,
            entity: current,
          ),
        );
      }
    });
    on<_Edited>((event, emit) => emit(_Loaded(_applyOverrides(event.notice))));
    on<_SetBookmark>((event, emit) {
      final entity = state.entity;
      if (entity == null) return;
      _bookmarkOverride = event.bookmarked;
      emit(_Loaded(entity.copyWith(isBookmarked: event.bookmarked)));
    });
    on<_SyncReactions>((event, emit) {
      final entity = state.entity;
      if (entity == null) return;
      _reactionsOverride = event.reactions;
      emit(_Loaded(entity.copyWith(reactions: event.reactions)));
    });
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
    emit(_Loaded(optimistic));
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
      emit(
        NoticeState.error(
          error.toString(),
          statusCode: error.statusCode,
          entity: restored,
        ),
      );
      emit(_Loaded(restored));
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
    emit(_Loaded(_applyOverrides(state.entity ?? current)));
    try {
      final refreshed = await _repository.getNotice(current.id);
      if (seq != _reactionSeq) return;
      emit(_Loaded(_applyOverrides(refreshed)));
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

@freezed
sealed class NoticeState with _$NoticeState {
  const NoticeState._();
  const factory NoticeState.initial() = _Initial;
  const factory NoticeState.loaded(NoticeEntity entity) = _Loaded;
  const factory NoticeState.loading(NoticeEntity entity) = _Loading;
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
  bool get isDeleted => this is _Deleted;
}
