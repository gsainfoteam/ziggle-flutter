import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:injectable/injectable.dart';
import 'package:ziggle/app/modules/common/presentation/utils/reactive.dart';
import 'package:ziggle/app/modules/core/data/dio/status_code.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_cubit.dart';

part 'notice_list_bloc.freezed.dart';

@injectable
class NoticeListBloc extends Bloc<NoticeListEvent, NoticeListState> {
  final NoticeRepository _repository;

  NoticeType? _type;
  String? query;
  int _generation = 0;
  int? _revalidationGeneration;
  bool _failedLoadMore = false;
  final _pendingDeletedIds = <int>{};
  final _pendingUpdated = <int, NoticeEntity>{};
  late final StreamSubscription<int> _deletedSub;
  late final StreamSubscription<NoticeEntity> _updatedSub;

  NoticeListBloc(this._repository) : super(const _Initial()) {
    _deletedSub = V5FeedCubit.deletedNotices.listen((id) {
      if (!isClosed) add(NoticeListEvent.syncDeleted(id));
    });
    _updatedSub = V5FeedCubit.updatedNotices.listen((notice) {
      if (!isClosed) add(NoticeListEvent.syncUpdated(notice));
    });
    on<_SearchEvent>((event, emit) async {
      final generation = ++_generation;
      _revalidationGeneration = null;
      _failedLoadMore = false;
      _pendingDeletedIds.clear();
      _pendingUpdated.clear();
      try {
        if (event is _Load) {
          emit(const _Loading());
          _type = event.type;
          query = event.query;
          final notices = await _repository.getNotices(
            type: _type!,
            search: _type != NoticeType.group ? query : null,
            groupId: _type == NoticeType.group ? query : null,
          );
          if (generation != _generation) return;
          final filtered = _applyPending(notices.list);
          final removedCount = notices.list.length - filtered.length;
          emit(
            _Loaded(
              notices: filtered,
              total: (notices.total - removedCount).clamp(
                filtered.length,
                notices.total,
              ),
            ),
          );
        } else if (event is _Reset) {
          query = null;
          emit(const _Initial());
        }
      } catch (e) {
        if (generation != _generation) return;
        emit(_Error(e.toString(), statusCode: e.statusCode));
      }
    }, transformer: makeEventThrottler());
    on<_Refresh>((event, emit) async {
      final type = _type;
      if (type == null) return;
      final generation = ++_generation;
      _revalidationGeneration = null;
      _failedLoadMore = false;
      _pendingDeletedIds.clear();
      _pendingUpdated.clear();
      try {
        emit(_Loading(notices: state.notices, total: state.total));
        final notices = await _repository.getNotices(
          type: type,
          search: type != NoticeType.group ? query : null,
          groupId: type == NoticeType.group ? query : null,
        );
        if (generation != _generation) return;
        final filtered = _applyPending(notices.list);
        final removedCount = notices.list.length - filtered.length;
        emit(
          _Loaded(
            notices: filtered,
            total: (notices.total - removedCount).clamp(
              filtered.length,
              notices.total,
            ),
          ),
        );
      } catch (e) {
        if (generation != _generation) return;
        emit(
          _Error(
            e.toString(),
            notices: state.notices,
            total: state.total,
            statusCode: e.statusCode,
          ),
        );
      }
    });
    on<_LoadMore>((event, emit) async {
      final type = _type;
      if (type == null ||
          (state is! _Loaded && !(_failedLoadMore && state is _Error)) ||
          _revalidationGeneration != null) {
        return;
      }
      final generation = ++_generation;
      _pendingDeletedIds.clear();
      _pendingUpdated.clear();
      try {
        if (state.notices.length >= state.total) {
          _failedLoadMore = false;
          return;
        }
        emit(_Loading(notices: state.notices, total: state.total));
        final notices = await _repository.getNotices(
          type: type,
          offset: state.notices.length,
          search: type != NoticeType.group ? query : null,
          groupId: type == NoticeType.group ? query : null,
        );
        if (generation != _generation) return;
        _failedLoadMore = false;
        final existing = {
          for (final n in state.notices)
            if (!_pendingDeletedIds.contains(n.id))
              n.id: _pendingUpdated[n.id] ?? n,
          for (final n in notices.list)
            if (!_pendingDeletedIds.contains(n.id))
              n.id: _pendingUpdated[n.id] ?? n,
        };
        final merged = existing.values.toList();
        emit(
          _Loaded(
            notices: merged,
            total: notices.total < merged.length ? merged.length : notices.total,
          ),
        );
      } catch (e) {
        if (generation != _generation) return;
        _failedLoadMore = true;
        emit(
          NoticeListState.error(
            e.toString(),
            notices: state.notices,
            total: state.total,
            statusCode: e.statusCode,
          ),
        );
      }
    });
    on<_SyncDeleted>((event, emit) {
      _pendingDeletedIds.add(event.id);
      _pendingUpdated.remove(event.id);
      final next = state.notices.where((n) => n.id != event.id).toList();
      if (next.length == state.notices.length) return;
      final total = (state.total - 1).clamp(next.length, state.total);
      emit(_withNotices(next, total));
    });
    on<_SyncUpdated>((event, emit) async {
      final updated = event.notice;
      _pendingUpdated[updated.id] = updated;
      final index = state.notices.indexWhere((n) => n.id == updated.id);
      if (index != -1) {
        final next = List<NoticeEntity>.from(state.notices);
        next[index] = updated;
        emit(_withNotices(next, state.total));
      }
      final type = _type;
      final activeQuery = query?.trim();
      if (type == null ||
          type == NoticeType.group ||
          activeQuery == null ||
          activeQuery.isEmpty) {
        return;
      }
      final generation = ++_generation;
      _revalidationGeneration = generation;
      try {
        final limit = state.notices.length > 10 ? state.notices.length : null;
        final notices = await _repository.getNotices(
          type: type,
          limit: limit,
          search: activeQuery,
        );
        if (isClosed ||
            generation != _generation ||
            query?.trim() != activeQuery) {
          return;
        }
        final filtered = _filterDeleted(notices.list);
        final removedCount = notices.list.length - filtered.length;
        emit(
          _Loaded(
            notices: filtered,
            total: (notices.total - removedCount).clamp(
              filtered.length,
              notices.total,
            ),
          ),
        );
      } catch (e) {
        if (isClosed ||
            generation != _generation ||
            query?.trim() != activeQuery ||
            !state.isLoading) {
          return;
        }
        if (state.notices.isEmpty) {
          emit(_Error(e.toString(), statusCode: e.statusCode));
        } else {
          emit(_Loaded(notices: state.notices, total: state.total));
        }
      } finally {
        if (_revalidationGeneration == generation) {
          _revalidationGeneration = null;
        }
      }
    });
    on<_AddLike>((event, emit) async {
      if (state is! _Loaded) return;
      try {
        final notice = event.notice;
        final index = state.notices.indexWhere((n) => n.id == notice.id);
        if (index == -1) return;
        final notices = List<NoticeEntity>.from(state.notices);
        notices[index] = notice.addReaction(NoticeReaction.like);
        emit(_Loaded(notices: notices, total: state.total));
        final result = await _repository.addReaction(
          notice.id,
          NoticeReaction.like.emoji,
        );
        notices[index] = notices[index].copyWith(reactions: result.reactions);
        emit(_Loaded(notices: notices, total: state.total));
      } catch (e) {
        emit(
          NoticeListState.error(
            e.toString(),
            notices: state.notices,
            statusCode: e.statusCode,
          ),
        );
      }
    });
    on<_RemoveLike>((event, emit) async {
      if (state is! _Loaded) return;
      try {
        final notice = event.notice;
        final index = state.notices.indexWhere((n) => n.id == notice.id);
        if (index == -1) return;
        final notices = List<NoticeEntity>.from(state.notices);
        notices[index] = notice.removeReaction(NoticeReaction.like);
        emit(_Loaded(notices: notices, total: state.total));
        final result = await _repository.removeReaction(
          notice.id,
          NoticeReaction.like.emoji,
        );
        notices[index] = notices[index].copyWith(reactions: result.reactions);
        emit(_Loaded(notices: notices, total: state.total));
      } catch (e) {
        emit(
          NoticeListState.error(
            e.toString(),
            notices: state.notices,
            statusCode: e.statusCode,
          ),
        );
      }
    });
  }

  List<NoticeEntity> _filterDeleted(List<NoticeEntity> list) =>
      _pendingDeletedIds.isEmpty
      ? list
      : list.where((n) => !_pendingDeletedIds.contains(n.id)).toList();

  List<NoticeEntity> _applyPending(List<NoticeEntity> list) => [
    for (final n in list)
      if (!_pendingDeletedIds.contains(n.id)) _pendingUpdated[n.id] ?? n,
  ];

  NoticeListState _withNotices(List<NoticeEntity> notices, int total) =>
      switch (state) {
        _Initial() => _Initial(notices: notices, total: total),
        _Loading() => _Loading(notices: notices, total: total),
        _Loaded() => _Loaded(notices: notices, total: total),
        _Error(:final message, :final statusCode) => _Error(
          message,
          notices: notices,
          total: total,
          statusCode: statusCode,
        ),
      };

  @override
  Future<void> close() => Future.wait([
    _deletedSub.cancel(),
    _updatedSub.cancel(),
    super.close(),
  ]);

  static Future<void> refresh(BuildContext context) async {
    final bloc = context.read<NoticeListBloc>();
    final blocker = bloc.stream.firstWhere((state) => !state.isLoading);
    bloc.add(const NoticeListEvent.refresh());
    await blocker;
  }

  static Future<void> loadMore(BuildContext context) async {
    final bloc = context.read<NoticeListBloc>();
    final blocker = bloc.stream.firstWhere((state) => !state.isLoading);
    bloc.add(const NoticeListEvent.loadMore());
    await blocker;
  }

  static Future<void> retry(BuildContext context) async {
    final bloc = context.read<NoticeListBloc>();
    final blocker = bloc.stream.firstWhere((state) => !state.isLoading);
    bloc.add(
      bloc._failedLoadMore
          ? const NoticeListEvent.loadMore()
          : const NoticeListEvent.refresh(),
    );
    await blocker;
  }
}

mixin _SearchEvent implements NoticeListEvent {}

@Freezed(map: FreezedMapOptions.none, when: FreezedWhenOptions.none)
sealed class NoticeListEvent with _$NoticeListEvent {
  @With<_SearchEvent>()
  const factory NoticeListEvent.load(NoticeType type, {String? query}) = _Load;
  const factory NoticeListEvent.refresh() = _Refresh;
  const factory NoticeListEvent.loadMore() = _LoadMore;
  @With<_SearchEvent>()
  const factory NoticeListEvent.reset() = _Reset;
  const factory NoticeListEvent.addLike(NoticeEntity notice) = _AddLike;
  const factory NoticeListEvent.removeLike(NoticeEntity notice) = _RemoveLike;
  const factory NoticeListEvent.syncDeleted(int id) = _SyncDeleted;
  const factory NoticeListEvent.syncUpdated(NoticeEntity notice) = _SyncUpdated;
}

@freezed
sealed class NoticeListState with _$NoticeListState {
  const NoticeListState._();

  const factory NoticeListState.initial({
    @Default([]) List<NoticeEntity> notices,
    @Default(0) int total,
  }) = _Initial;
  const factory NoticeListState.loading({
    @Default([]) List<NoticeEntity> notices,
    @Default(0) int total,
  }) = _Loading;
  const factory NoticeListState.loaded({
    required List<NoticeEntity> notices,
    required int total,
  }) = _Loaded;
  const factory NoticeListState.error(
    String message, {
    @Default([]) List<NoticeEntity> notices,
    @Default(0) int total,
    int? statusCode,
  }) = _Error;

  bool get isLoading => this is _Loading;
  bool get showLoading => isLoading && notices.isEmpty;
}
