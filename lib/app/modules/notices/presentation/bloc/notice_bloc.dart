import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:injectable/injectable.dart';
import 'package:ziggle/app/modules/core/data/dio/status_code.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/event_type.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_cubit.dart';

part 'notice_bloc.freezed.dart';

@injectable
class NoticeBloc extends Bloc<NoticeEvent, NoticeState> {
  final NoticeRepository _repository;
  final AnalyticsRepository _analyticsRepository;
  bool _savingBookmark = false;
  bool? _bookmarkOverride;

  /// [initial] makes the bloc start as loaded with a notice the caller
  /// already has (e.g. from the feed), so the detail page can be built in
  /// the very first frame of its route transition instead of a frame later.
  NoticeBloc(
    this._repository,
    this._analyticsRepository, {
    @ignoreParam NoticeEntity? initial,
  }) : super(initial == null ? const _Initial() : _Loaded(initial)) {
    on<_Load>((event, emit) async {
      try {
        emit(_Loaded(event.entity));
        final loaded = await _repository.getNotice(
          event.entity.id,
          isViewed: true,
        );
        emit(
          _Loaded(
            _bookmarkOverride == null
                ? loaded
                : loaded.copyWith(isBookmarked: _bookmarkOverride),
          ),
        );
      } catch (e) {
        emit(NoticeState.error(e.toString(), statusCode: e.statusCode));
      }
    });
    on<_SendNotification>((event, emit) async {
      if (state.entity == null) return;
      try {
        emit(_Loading(state.entity!.copyWith(publishedAt: DateTime.now())));
        _analyticsRepository.logEvent(
          EventType.action,
          AnalyticsEvent.noticeSendNotification(state.entity!.id),
        );
        final entity = await _repository.sendNotification(state.entity!.id);
        emit(_Loaded(entity));
      } catch (e) {
        emit(NoticeState.error(e.toString(), statusCode: e.statusCode));
      }
    });
    on<_Delete>((event, emit) async {
      if (state.entity == null) return;
      try {
        emit(_Loading(state.entity!));
        _analyticsRepository.logEvent(
          EventType.action,
          AnalyticsEvent.noticeDelete(state.entity!.id),
        );
        await _repository.deleteNotice(state.entity!.id);
        emit(const _Deleted());
      } catch (e) {
        emit(NoticeState.error(e.toString(), statusCode: e.statusCode));
      }
    });
    on<_AddReaction>((event, emit) async {
      if (state.entity == null) return;
      try {
        emit(_Loaded(state.entity!.addReaction(event.reaction)));
        await _repository.addReaction(state.entity!.id, event.reaction.emoji);
        emit(_Loaded(await _repository.getNotice(state.entity!.id)));
      } catch (e) {
        emit(NoticeState.error(e.toString(), statusCode: e.statusCode));
      }
    });
    on<_RemoveReaction>((event, emit) async {
      if (state.entity == null) return;
      try {
        emit(_Loaded(state.entity!.removeReaction(event.reaction)));
        await _repository.removeReaction(
          state.entity!.id,
          event.reaction.emoji,
        );
        emit(_Loaded(await _repository.getNotice(state.entity!.id)));
      } catch (e) {
        emit(NoticeState.error(e.toString(), statusCode: e.statusCode));
      }
    });
    on<_GetFull>((event, emit) async {
      if (state.entity == null) return;
      try {
        emit(_Loading(state.entity!));
        final notice = await _repository.getNotice(
          state.entity!.id,
          getAllLanguages: true,
        );
        emit(
          _Loaded(
            _bookmarkOverride == null
                ? notice
                : notice.copyWith(isBookmarked: _bookmarkOverride),
          ),
        );
      } catch (e) {
        emit(NoticeState.error(e.toString(), statusCode: e.statusCode));
      }
    });
    on<_SetBookmark>((event, emit) {
      final entity = state.entity;
      if (entity == null) return;
      _bookmarkOverride = event.bookmarked;
      emit(_Loaded(entity.copyWith(isBookmarked: event.bookmarked)));
    });
  }

  Future<void> toggleBookmark() async {
    final entity = state.entity;
    if (entity == null || _savingBookmark) return;
    final saved = !entity.isBookmarked;
    _savingBookmark = true;
    try {
      await _repository.setBookmark(entity.id, saved);
      if (isClosed) return;
      add(NoticeEvent.setBookmark(saved));
      V5FeedCubit.notifyBookmark(entity.id, saved);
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
  const factory NoticeEvent.setBookmark(bool bookmarked) = _SetBookmark;
}

@freezed
sealed class NoticeState with _$NoticeState {
  const NoticeState._();
  const factory NoticeState.initial() = _Initial;
  const factory NoticeState.loaded(NoticeEntity entity) = _Loaded;
  const factory NoticeState.loading(NoticeEntity entity) = _Loading;
  const factory NoticeState.deleted() = _Deleted;
  const factory NoticeState.error(String message, {int? statusCode}) = _Error;

  NoticeEntity? get entity => mapOrNull(loaded: (state) => state.entity);
  bool get isLoaded => this is _Loaded;
  bool get isDeleted => this is _Deleted;
}
