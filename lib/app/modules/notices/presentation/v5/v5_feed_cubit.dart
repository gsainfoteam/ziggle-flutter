import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/modules/core/data/dio/status_code.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_reaction_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_list_bloc.dart';

enum V5List { feed, bookmarks }

typedef V5FeedState = ({
  NoticeType category,
  NoticeListState feed,
  NoticeListState bookmarks,
});

typedef V5BookmarkChange = ({int id, bool bookmarked, Object? source});
typedef V5ReactionChange = ({
  int id,
  List<NoticeReactionEntity> reactions,
  Object? source,
});

/// The two tabs share card changes, but have independent pagination.
class V5FeedCubit extends Cubit<V5FeedState> {
  V5FeedCubit(this._repository)
    : super((
        category: NoticeType.all,
        feed: const NoticeListState.initial(),
        bookmarks: const NoticeListState.initial(),
      )) {
    _bookmarkSub = _bookmarkChanges.stream.listen((change) {
      if (change.source == this) return;
      _applyBookmark(change.id, change.bookmarked);
    });
    _reactionSub = _reactionChanges.stream.listen((change) {
      if (change.source == this) return;
      _applyReactions(change.id, change.reactions);
    });
  }

  static final _bookmarkChanges =
      StreamController<V5BookmarkChange>.broadcast();
  static final _reactionChanges =
      StreamController<V5ReactionChange>.broadcast();

  static Stream<V5BookmarkChange> get bookmarkChanges =>
      _bookmarkChanges.stream;

  static Stream<V5ReactionChange> get reactionChanges =>
      _reactionChanges.stream;

  static void notifyBookmark(int id, bool bookmarked, {Object? source}) =>
      _bookmarkChanges.add((id: id, bookmarked: bookmarked, source: source));

  static void notifyReactions(
    int id,
    List<NoticeReactionEntity> reactions, {
    Object? source,
  }) => _reactionChanges.add((id: id, reactions: reactions, source: source));

  final NoticeRepository _repository;
  late final StreamSubscription<V5BookmarkChange> _bookmarkSub;
  late final StreamSubscription<V5ReactionChange> _reactionSub;
  final _requests = <V5List, _PageRequest>{};
  final _savingBookmarks = <int>{};
  final _savingLikes = <int>{};

  @override
  Future<void> close() async {
    await _bookmarkSub.cancel();
    await _reactionSub.cancel();
    return super.close();
  }

  NoticeListState _list(V5List tab) =>
      tab == V5List.feed ? state.feed : state.bookmarks;

  void _set(V5List tab, NoticeListState list) {
    emit((
      category: state.category,
      feed: tab == V5List.feed ? list : state.feed,
      bookmarks: tab == V5List.bookmarks ? list : state.bookmarks,
    ));
  }

  Future<void> select(NoticeType category) async {
    if (category == state.category) return;
    emit((
      category: category,
      feed: const NoticeListState.initial(),
      bookmarks: state.bookmarks,
    ));
    await load(V5List.feed);
  }

  Future<void> load(V5List tab, {bool more = false}) async {
    final current = _list(tab);
    if (more &&
        (current.isLoading || current.notices.length >= current.total)) {
      return;
    }
    final request = _requests[tab] = _PageRequest();
    final offset = more ? current.notices.length : 0;
    _set(
      tab,
      NoticeListState.loading(notices: current.notices, total: current.total),
    );
    try {
      final page = tab == V5List.bookmarks
          ? await _repository.getBookmarks(offset: offset)
          : await _repository.getNotices(type: state.category, offset: offset);
      if (isClosed || request != _requests[tab]) return;
      final items = {
        if (more)
          for (final n in _list(tab).notices) n.id: n,
        for (final n in page.list) n.id: request.merge(n),
      };
      _set(
        tab,
        NoticeListState.loaded(
          notices: items.values.toList(),
          total: more && items.length == offset ? offset : page.total,
        ),
      );
    } catch (e) {
      if (isClosed || request != _requests[tab]) return;
      final previous = _list(tab);
      _set(
        tab,
        NoticeListState.error(
          e.toString(),
          statusCode: e.statusCode,
          notices: previous.notices,
          total: previous.total,
        ),
      );
    } finally {
      if (_requests[tab] == request) _requests.remove(tab);
    }
  }

  Future<void> toggleBookmark(NoticeEntity notice) async {
    final saved = !notice.isBookmarked;
    if (!_savingBookmarks.add(notice.id)) return;
    try {
      await _repository.setBookmark(notice.id, saved);
      if (isClosed) return;
      await _applyBookmark(notice.id, saved);
      notifyBookmark(notice.id, saved, source: this);
    } finally {
      _savingBookmarks.remove(notice.id);
    }
  }

  Future<void> _applyBookmark(int id, bool saved) async {
    if (isClosed) return;
    _requests[V5List.feed]?.bookmarks[id] = saved;
    _update(V5List.feed, id, (n) => n.copyWith(isBookmarked: saved));
    if (saved || state.bookmarks.isLoading) {
      // Insertion position depends on the server's recent ordering.
      if (state.bookmarks != const NoticeListState.initial()) {
        await load(V5List.bookmarks);
      }
    } else {
      _update(V5List.bookmarks, id, (_) => null);
    }
  }

  Future<void> toggleLike(NoticeEntity notice) async {
    const fire = NoticeReaction.like;
    if (!_savingLikes.add(notice.id)) return;
    final optimistic = notice.reacted(fire)
        ? notice.removeReaction(fire)
        : notice.addReaction(fire);
    _applyReactions(notice.id, optimistic.reactions);
    notifyReactions(notice.id, optimistic.reactions, source: this);
    try {
      final result = notice.reacted(fire)
          ? await _repository.removeReaction(notice.id, fire.emoji)
          : await _repository.addReaction(notice.id, fire.emoji);
      if (!isClosed) {
        _applyReactions(notice.id, result.reactions);
      }
      notifyReactions(notice.id, result.reactions, source: this);
    } catch (_) {
      if (!isClosed) {
        _applyReactions(notice.id, notice.reactions);
      }
      notifyReactions(notice.id, notice.reactions, source: this);
      rethrow;
    } finally {
      _savingLikes.remove(notice.id);
    }
  }

  void _applyReactions(int id, List<NoticeReactionEntity> reactions) {
    if (isClosed) return;
    for (final tab in V5List.values) {
      _requests[tab]?.reactions[id] = reactions;
      _update(tab, id, (n) => n.copyWith(reactions: reactions));
    }
  }

  void _update(
    V5List tab,
    int id,
    NoticeEntity? Function(NoticeEntity) change,
  ) {
    final current = _list(tab);
    final items = [...current.notices];
    final index = items.indexWhere((n) => n.id == id);
    if (index < 0) return;
    final updated = change(items[index]);
    if (updated == null) {
      items.removeAt(index);
    } else {
      items[index] = updated;
    }
    final total = current.total - (updated == null ? 1 : 0);
    _set(
      tab,
      current.isLoading
          ? NoticeListState.loading(notices: items, total: total)
          : NoticeListState.loaded(notices: items, total: total),
    );
    if (items.isEmpty && total > 0) load(tab);
  }
}

/// A refresh can return an older snapshot after a successful card action.
/// Replay only the fields changed while this particular request was pending.
class _PageRequest {
  final bookmarks = <int, bool>{};
  final reactions = <int, List<NoticeReactionEntity>>{};

  NoticeEntity merge(NoticeEntity notice) {
    final saved = bookmarks[notice.id];
    final fire = reactions[notice.id];
    if (saved == null && fire == null) return notice;
    return notice.copyWith(isBookmarked: saved, reactions: fire);
  }
}
