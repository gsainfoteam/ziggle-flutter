import 'dart:async';
import 'dart:collection';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/modules/core/data/dio/status_code.dart';
import 'package:ziggle/app/modules/core/domain/enums/api_channel.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_list_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_reaction_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_list_bloc.dart';

enum V5List { feed, bookmarks, written }

typedef V5FeedState = ({
  NoticeType category,
  NoticeListState feed,
  NoticeListState bookmarks,
  NoticeListState written,
});

typedef V5BookmarkChange = ({int id, bool bookmarked, Object? source});
typedef V5ReactionChange = ({
  int id,
  List<NoticeReactionEntity> reactions,
  Object? source,
});

/// The two tabs share card changes, but have independent pagination.
class V5FeedCubit extends Cubit<V5FeedState> {
  V5FeedCubit(this._repository, {String? houseUnionAuthorId})
    : _houseUnionAuthorId =
          houseUnionAuthorId ?? ApiChannel.byMode().houseUnionAuthorId,
      super((
        category: NoticeType.all,
        feed: const NoticeListState.initial(),
        bookmarks: const NoticeListState.initial(),
        written: const NoticeListState.initial(),
      )) {
    _bookmarkSub = _bookmarkChanges.stream.listen((change) {
      if (change.source == this) return;
      _applyBookmark(change.id, change.bookmarked);
    });
    _reactionSub = _reactionChanges.stream.listen((change) {
      if (change.source == this) return;
      _applyReactions(change.id, change.reactions);
    });
    _deletedSub = _deletedNotices.stream.listen(_applyDeleted);
    _updatedSub = _updatedNotices.stream.listen(_applyUpdated);
  }

  static final _bookmarkChanges =
      StreamController<V5BookmarkChange>.broadcast();
  static final _reactionChanges =
      StreamController<V5ReactionChange>.broadcast();
  static final _deletedNotices = StreamController<int>.broadcast();
  static final _updatedNotices = StreamController<NoticeEntity>.broadcast();

  static Stream<V5BookmarkChange> get bookmarkChanges =>
      _bookmarkChanges.stream;

  static Stream<V5ReactionChange> get reactionChanges =>
      _reactionChanges.stream;

  static Stream<int> get deletedNotices => _deletedNotices.stream;

  static Stream<NoticeEntity> get updatedNotices => _updatedNotices.stream;

  static void notifyBookmark(int id, bool bookmarked, {Object? source}) =>
      _bookmarkChanges.add((id: id, bookmarked: bookmarked, source: source));

  static void notifyReactions(
    int id,
    List<NoticeReactionEntity> reactions, {
    Object? source,
  }) => _reactionChanges.add((id: id, reactions: reactions, source: source));

  static void notifyDeleted(int id) => _deletedNotices.add(id);

  static void notifyUpdated(NoticeEntity notice) => _updatedNotices.add(notice);

  final NoticeRepository _repository;
  final String _houseUnionAuthorId;
  late final StreamSubscription<V5BookmarkChange> _bookmarkSub;
  late final StreamSubscription<V5ReactionChange> _reactionSub;
  late final StreamSubscription<int> _deletedSub;
  late final StreamSubscription<NoticeEntity> _updatedSub;
  final _requests = <V5List, _PageRequest>{};
  final _failedLoadMore = <V5List, bool>{};
  static final _savingBookmarks = <int>{};
  static final _savingLikes = <int>{};
  _AcademicHouseCursor? _academicCursor;

  @override
  Future<void> close() async {
    await _bookmarkSub.cancel();
    await _reactionSub.cancel();
    await _deletedSub.cancel();
    await _updatedSub.cancel();
    return super.close();
  }

  NoticeListState _list(V5List tab) => switch (tab) {
    V5List.feed => state.feed,
    V5List.bookmarks => state.bookmarks,
    V5List.written => state.written,
  };

  void _set(V5List tab, NoticeListState list) {
    emit((
      category: state.category,
      feed: tab == V5List.feed ? list : state.feed,
      bookmarks: tab == V5List.bookmarks ? list : state.bookmarks,
      written: tab == V5List.written ? list : state.written,
    ));
  }

  Future<void> select(NoticeType category) async {
    if (category == state.category) return;
    _academicCursor = null;
    _failedLoadMore.remove(V5List.feed);
    emit((
      category: category,
      feed: const NoticeListState.initial(),
      bookmarks: state.bookmarks,
      written: state.written,
    ));
    await load(V5List.feed);
  }

  /// Retries the most recent failed load on [tab], preserving pagination when
  /// the failure happened during `more: true`.
  Future<void> retry(V5List tab) =>
      load(tab, more: _failedLoadMore[tab] ?? false);

  Future<void> load(
    V5List tab, {
    bool more = false,
    bool silent = false,
  }) async {
    final current = _list(tab);
    if (more &&
        (current.isLoading || current.notices.length >= current.total)) {
      return;
    }
    // A silent refresh replacing a visible load owns its loading state too.
    final suppressError = silent && !current.isLoading;
    final request = _requests[tab] = _PageRequest();
    final offset = more ? current.notices.length : 0;
    if (!silent) {
      _set(
        tab,
        NoticeListState.loading(notices: current.notices, total: current.total),
      );
    }
    try {
      if (tab == V5List.feed && state.category == NoticeType.academic) {
        final cursor = more && _academicCursor != null
            ? _academicCursor!.clone()
            : _AcademicHouseCursor(
                academic: (offset, limit) => _repository.getNotices(
                  type: NoticeType.academic,
                  offset: offset,
                  limit: limit,
                ),
                house: (offset, limit) => _repository.getNotices(
                  type: NoticeType.all,
                  authorId: _houseUnionAuthorId,
                  offset: offset,
                  limit: limit,
                ),
                houseUnionAuthorId: _houseUnionAuthorId,
              );
        final page = await cursor.nextPage();
        if (isClosed || request != _requests[tab]) return;
        for (final entry in request.updated.entries) {
          cursor.updateBuffered(entry.key, (_) => entry.value);
        }
        for (final id in request.deletedIds) {
          cursor.removeDeleted(id);
        }
        for (final entry in request.bookmarks.entries) {
          cursor.updateBuffered(
            entry.key,
            (n) => n.copyWith(isBookmarked: entry.value),
          );
        }
        for (final entry in request.reactions.entries) {
          cursor.updateBuffered(
            entry.key,
            (n) => n.copyWith(reactions: entry.value),
          );
        }
        _academicCursor = cursor;
        final items = {
          if (more)
            for (final n in _list(tab).notices)
              if (!request.deletedIds.contains(n.id)) n.id: n,
          for (final n in page.items)
            if (!request.deletedIds.contains(n.id)) n.id: request.merge(n),
        };
        final notices = items.values.toList();
        final stalled = more && notices.length == offset && !page.progressed;
        final total = !page.hasMore || stalled
            ? notices.length
            : (page.estimatedTotal > notices.length
                  ? page.estimatedTotal
                  : notices.length + 1);
        _failedLoadMore.remove(tab);
        _set(tab, NoticeListState.loaded(notices: notices, total: total));
      } else {
        final page = switch (tab) {
          V5List.bookmarks => await _repository.getBookmarks(offset: offset),
          V5List.written => await _repository.getNotices(
            type: NoticeType.written,
            offset: offset,
          ),
          V5List.feed => await _repository.getNotices(
            type: state.category,
            offset: offset,
          ),
        };
        if (isClosed || request != _requests[tab]) return;
        final items = {
          if (more)
            for (final n in _list(tab).notices)
              if (!request.deletedIds.contains(n.id)) n.id: n,
          for (final n in page.list)
            if (!request.deletedIds.contains(n.id)) n.id: request.merge(n),
        };
        _failedLoadMore.remove(tab);
        _set(
          tab,
          NoticeListState.loaded(
            notices: items.values.toList(),
            total: more && items.length == offset ? offset : page.total,
          ),
        );
      }
    } catch (e) {
      if (isClosed || request != _requests[tab] || suppressError) return;
      _failedLoadMore[tab] = more;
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
      if (isClosed) {
        notifyBookmark(notice.id, saved, source: this);
        return;
      }
      await _applyBookmark(notice.id, saved, broadcast: true);
    } finally {
      _savingBookmarks.remove(notice.id);
    }
  }

  Future<void> _applyBookmark(
    int id,
    bool saved, {
    bool broadcast = false,
  }) async {
    if (isClosed) return;
    _academicCursor?.updateBuffered(id, (n) => n.copyWith(isBookmarked: saved));
    for (final tab in const [V5List.feed, V5List.written]) {
      _requests[tab]?.bookmarks[id] = saved;
      _update(tab, id, (n) => n.copyWith(isBookmarked: saved));
    }
    if (!saved) {
      _update(V5List.bookmarks, id, (_) => null);
    }
    if (broadcast) notifyBookmark(id, saved, source: this);

    final bookmarks = state.bookmarks;
    // Reload for server ordering, an outdated request, or unseen bookmarks.
    if (bookmarks != const NoticeListState.initial() &&
        (saved ||
            bookmarks.isLoading ||
            (bookmarks.notices.isEmpty && bookmarks.total > 0))) {
      await load(V5List.bookmarks);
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
    _academicCursor?.updateBuffered(id, (n) => n.copyWith(reactions: reactions));
    for (final tab in V5List.values) {
      _requests[tab]?.reactions[id] = reactions;
      _update(tab, id, (n) => n.copyWith(reactions: reactions));
    }
  }

  void _applyDeleted(int id) {
    if (isClosed) return;
    _academicCursor?.removeDeleted(id);
    for (final tab in V5List.values) {
      _requests[tab]?.deletedIds.add(id);
      final beforeLength = _list(tab).notices.length;
      _update(tab, id, (_) => null);
      final updated = _list(tab);
      if (updated.notices.length < beforeLength &&
          !updated.isLoading &&
          updated.notices.isEmpty &&
          updated.total > 0) {
        unawaited(load(tab));
      }
    }
  }

  void _applyUpdated(NoticeEntity notice) {
    if (isClosed) return;
    _academicCursor?.updateBuffered(notice.id, (_) => notice);
    for (final tab in V5List.values) {
      _requests[tab]?.updated[notice.id] = notice;
      _update(tab, notice.id, (_) => notice);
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
  }
}

/// A refresh can return an older snapshot after a successful card action.
/// Replay only the fields changed while this particular request was pending.
class _PageRequest {
  final bookmarks = <int, bool>{};
  final reactions = <int, List<NoticeReactionEntity>>{};
  final deletedIds = <int>{};
  final updated = <int, NoticeEntity>{};

  NoticeEntity merge(NoticeEntity notice) {
    final base = updated[notice.id] ?? notice;
    final saved = bookmarks[notice.id];
    final fire = reactions[notice.id];
    if (saved == null && fire == null) return base;
    return base.copyWith(isBookmarked: saved, reactions: fire);
  }
}

typedef _StreamFetcher = Future<NoticeListEntity> Function(
  int offset,
  int limit,
);

/// Merges two newest-first notice streams (`category=ACADEMIC` and
/// `author-id=<houseUnionAuthorId>`) in parallel with per-stream lookahead
/// buffers, cross-page ID deduplication, and defensive client-side author
/// filtering for backends that do not yet support `author-id`.
class _AcademicHouseCursor {
  _AcademicHouseCursor({
    required _StreamFetcher academic,
    required _StreamFetcher house,
    required String houseUnionAuthorId,
  }) : _academic = _FeedStream(academic),
       _house = _FeedStream(
         house,
         expectedAuthorId: houseUnionAuthorId,
         exhausted: houseUnionAuthorId.isEmpty,
       ),
       _emittedIds = <int>{};

  _AcademicHouseCursor._cloned(
    this._academic,
    this._house,
    this._emittedIds,
  );

  static const _pageSize = 10;
  static const _maxRefillRounds = 10;

  final _FeedStream _academic;
  final _FeedStream _house;
  final Set<int> _emittedIds;

  _AcademicHouseCursor clone() => _AcademicHouseCursor._cloned(
    _academic.clone(),
    _house.clone(),
    Set<int>.of(_emittedIds),
  );

  void updateBuffered(int id, NoticeEntity Function(NoticeEntity) change) {
    _academic.updateBuffered(id, change);
    _house.updateBuffered(id, change);
  }

  void removeDeleted(int id) {
    _emittedIds.add(id);
    _academic.removeDeleted(id);
    _house.removeDeleted(id);
  }

  Future<
    ({
      List<NoticeEntity> items,
      bool hasMore,
      int estimatedTotal,
      bool progressed,
    })
  >
  nextPage({int pageSize = _pageSize}) async {
    final startAcademicOffset = _academic.offset;
    final startHouseOffset = _house.offset;
    final result = <NoticeEntity>[];
    for (var round = 0; round < _maxRefillRounds && result.length < pageSize; round++) {
      _dropEmitted(_academic);
      _dropEmitted(_house);

      final needed = pageSize - result.length;
      final fetchAcademic =
          !_academic.exhausted && _academic.buffer.length < needed;
      final fetchHouse = !_house.exhausted && _house.buffer.length < needed;

      if (fetchAcademic && fetchHouse) {
        await Future.wait([
          _academic.fetchNext(pageSize),
          _house.fetchNext(pageSize),
        ]);
      } else if (fetchAcademic) {
        await _academic.fetchNext(pageSize);
      } else if (fetchHouse) {
        await _house.fetchNext(pageSize);
      }

      while (result.length < pageSize) {
        _dropEmitted(_academic);
        _dropEmitted(_house);
        final a = _academic.buffer.isNotEmpty ? _academic.buffer.first : null;
        final b = _house.buffer.isNotEmpty ? _house.buffer.first : null;
        if (a == null && b == null) break;
        // Wait to refill an unexhausted empty stream before emitting from the
        // other stream so cross-page ordering stays strictly newest-first.
        if ((a == null && !_academic.exhausted) ||
            (b == null && !_house.exhausted)) {
          break;
        }
        final NoticeEntity picked;
        if (a != null && b != null) {
          picked = _compareNewestFirst(a, b) <= 0
              ? _academic.buffer.removeFirst()
              : _house.buffer.removeFirst();
        } else if (a != null) {
          picked = _academic.buffer.removeFirst();
        } else {
          picked = _house.buffer.removeFirst();
        }
        if (_emittedIds.add(picked.id)) {
          result.add(picked);
        }
      }

      if (!_academic.hasMore && !_house.hasMore) break;
    }

    // If the refill budget was reached while one stream still had buffered
    // items, emit them instead of returning an empty or stunted page.
    while (result.length < pageSize) {
      _dropEmitted(_academic);
      _dropEmitted(_house);
      final a = _academic.buffer.isNotEmpty ? _academic.buffer.first : null;
      final b = _house.buffer.isNotEmpty ? _house.buffer.first : null;
      if (a == null && b == null) break;
      final NoticeEntity picked;
      if (a != null && b != null) {
        picked = _compareNewestFirst(a, b) <= 0
            ? _academic.buffer.removeFirst()
            : _house.buffer.removeFirst();
      } else if (a != null) {
        picked = _academic.buffer.removeFirst();
      } else {
        picked = _house.buffer.removeFirst();
      }
      if (_emittedIds.add(picked.id)) {
        result.add(picked);
      }
    }

    _dropEmitted(_academic);
    _dropEmitted(_house);
    final hasMore = _academic.hasMore || _house.hasMore;
    final remaining = _academic.remainingEstimate + _house.remainingEstimate;
    final progressed =
        result.isNotEmpty ||
        _academic.offset > startAcademicOffset ||
        _house.offset > startHouseOffset;
    return (
      items: result,
      hasMore: hasMore,
      estimatedTotal: hasMore
          ? _emittedIds.length + (remaining > 0 ? remaining : 1)
          : _emittedIds.length,
      progressed: progressed,
    );
  }

  void _dropEmitted(_FeedStream stream) {
    while (stream.buffer.isNotEmpty &&
        _emittedIds.contains(stream.buffer.first.id)) {
      stream.buffer.removeFirst();
    }
  }

  static int _compareNewestFirst(NoticeEntity a, NoticeEntity b) {
    final byDate = b.createdAt.compareTo(a.createdAt);
    if (byDate != 0) return byDate;
    return b.id.compareTo(a.id);
  }
}

class _FeedStream {
  _FeedStream(
    this._fetch, {
    this.expectedAuthorId,
    this.offset = 0,
    this.total,
    this.exhausted = false,
    Queue<NoticeEntity>? buffer,
    Set<int>? fetchedIds,
  }) : buffer = buffer ?? Queue<NoticeEntity>(),
       _fetchedIds = fetchedIds ?? <int>{};

  final _StreamFetcher _fetch;
  final String? expectedAuthorId;
  int offset;
  int? total;
  bool exhausted;
  final Queue<NoticeEntity> buffer;
  final Set<int> _fetchedIds;

  bool get hasMore => buffer.isNotEmpty || !exhausted;

  int get remainingEstimate {
    final unFetched = exhausted || total == null
        ? 0
        : (total! - offset).clamp(0, 1 << 30);
    return buffer.length + unFetched;
  }

  _FeedStream clone() => _FeedStream(
    _fetch,
    expectedAuthorId: expectedAuthorId,
    offset: offset,
    total: total,
    exhausted: exhausted,
    buffer: Queue<NoticeEntity>.of(buffer),
    fetchedIds: Set<int>.of(_fetchedIds),
  );

  void updateBuffered(int id, NoticeEntity Function(NoticeEntity) change) {
    if (buffer.isEmpty) return;
    var changed = false;
    final updated = <NoticeEntity>[];
    for (final item in buffer) {
      if (item.id == id) {
        updated.add(change(item));
        changed = true;
      } else {
        updated.add(item);
      }
    }
    if (!changed) return;
    buffer
      ..clear()
      ..addAll(updated);
  }

  void removeDeleted(int id) {
    if (!_fetchedIds.remove(id)) return;
    // The server's later items moved up by one.
    offset--;
    buffer.removeWhere((item) => item.id == id);
  }

  Future<void> fetchNext(int limit) async {
    if (exhausted) return;
    final page = await _fetch(offset, limit);
    _fetchedIds.addAll(page.list.map((n) => n.id));
    final items = expectedAuthorId == null
        ? page.list
        : page.list.where((n) => n.author.uuid == expectedAuthorId);
    total = page.total;
    offset += page.list.length;
    buffer.addAll(items);
    if (page.list.isEmpty || page.list.length < limit || offset >= page.total) {
      exhausted = true;
    }
  }
}
