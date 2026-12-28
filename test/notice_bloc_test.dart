import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/modules/core/data/repositories/mock_analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_bloc.dart';

NoticeEntity _notice(String content) =>
    NoticeEntity.mock(id: 42, createdAt: DateTime(2026), title: '', content: content);

class _Repository extends Fake implements NoticeRepository {
  final single = <Completer<NoticeEntity>>[];
  final full = <Completer<NoticeEntity>>[];
  final send = <Completer<NoticeEntity>>[];
  final deletes = <Completer<void>>[];
  bool deferDelete = false;

  @override
  Future<NoticeEntity> getNotice(
    int id, {
    bool isViewed = false,
    bool getAllLanguages = false,
    Language? lang,
  }) {
    final response = Completer<NoticeEntity>();
    (getAllLanguages ? full : single).add(response);
    return response.future;
  }

  @override
  Future<NoticeEntity> sendNotification(int id) {
    final response = Completer<NoticeEntity>();
    send.add(response);
    return response.future;
  }

  @override
  Future<NoticeEntity> addReaction(int id, String emoji) async =>
      _notice('reaction').addReaction(NoticeReaction.like);

  @override
  Future<void> deleteNotice(int id) {
    if (!deferDelete) return Future<void>.value();
    final response = Completer<void>();
    deletes.add(response);
    return response.future;
  }
}

void main() {
  late _Repository repo;
  late NoticeBloc bloc;

  setUp(() {
    repo = _Repository();
    bloc = NoticeBloc(repo, MockAnalyticsRepository(), initial: _notice('feed'));
    addTearDown(bloc.close);
  });

  String? content() => bloc.state.entity?.contents.current;

  Future<void> openEditorBeforeDetailLoads() {
    bloc
      ..add(NoticeEvent.load(_notice('feed')))
      ..add(const NoticeEvent.getFull());
    return pumpEventQueue();
  }

  test('a late detail response does not replace the loaded languages', () async {
    await openEditorBeforeDetailLoads();
    repo.full.single.complete(_notice('full'));
    await pumpEventQueue();
    expect(bloc.state.isFull, isTrue);

    repo.single.single.complete(_notice('single'));
    await pumpEventQueue();
    expect(bloc.state.isFull, isTrue);
    expect(content(), 'full');
  });

  test('an early detail response does not make the editor ready', () async {
    await openEditorBeforeDetailLoads();
    repo.single.single.complete(_notice('single'));
    await pumpEventQueue();
    expect(content(), 'single');
    expect(bloc.state.isFull, isFalse);

    repo.full.single.completeError(StateError('offline'));
    await pumpEventQueue();
    expect(bloc.state.isFullFailed, isTrue);
    expect(content(), 'single');
  });

  test('a late detail response keeps offering to load every language', () async {
    await openEditorBeforeDetailLoads();
    repo.full.single.completeError(StateError('offline'));
    await pumpEventQueue();
    repo.single.single.complete(_notice('single'));
    await pumpEventQueue();
    expect(bloc.state.isFullFailed, isTrue);
    expect(content(), 'single');
  });

  test('a late detail failure leaves the loaded languages alone', () async {
    await openEditorBeforeDetailLoads();
    repo.full.single.complete(_notice('full'));
    await pumpEventQueue();
    repo.single.single.completeError(StateError('offline'));
    await pumpEventQueue();
    expect(bloc.state.isFull, isTrue);
    expect(content(), 'full');
  });

  test('reactions and bookmarks do not make the editor ready', () async {
    bloc.add(const NoticeEvent.getFull());
    await pumpEventQueue();
    bloc
      ..add(const NoticeEvent.setBookmark(true))
      ..add(const NoticeEvent.addReaction(NoticeReaction.like));
    await pumpEventQueue();
    expect(bloc.state.isFull, isFalse);
    expect(bloc.state.entity?.isBookmarked, isTrue);

    repo.full.single.complete(_notice('full'));
    await pumpEventQueue();
    for (final response in repo.single) {
      response.complete(_notice('single'));
    }
    await pumpEventQueue();
    expect(bloc.state.isFull, isTrue);
    expect(content(), 'full');
    expect(bloc.state.entity?.isBookmarked, isTrue);
    expect(bloc.state.entity?.reacted(NoticeReaction.like), isTrue);
  });

  test('an older full response does not undo an edit', () async {
    bloc.add(const NoticeEvent.getFull());
    await pumpEventQueue();
    bloc.add(NoticeEvent.edited(_notice('edited')));
    await pumpEventQueue();
    repo.full.single.complete(_notice('full'));
    await pumpEventQueue();
    expect(content(), 'edited');
  });

  test('a late detail response does not bring back a deleted notice', () async {
    bloc.add(NoticeEvent.load(_notice('feed')));
    await pumpEventQueue();
    bloc.add(const NoticeEvent.delete());
    await pumpEventQueue();
    repo.single.single.complete(_notice('single'));
    await pumpEventQueue();
    expect(bloc.state.isDeleted, isTrue);
  });

  test(
    'a sendNotification response preserves loaded full languages and FullNotice state (N4)',
    () async {
      bloc
        ..add(const NoticeEvent.sendNotification())
        ..add(const NoticeEvent.getFull());
      await pumpEventQueue();

      repo.full.single.complete(_notice('full'));
      await pumpEventQueue();
      expect(bloc.state.isFull, isTrue);
      expect(content(), 'full');

      final publishedAt = DateTime(2020);
      repo.send.single.complete(
        _notice('single-send').copyWith(publishedAt: publishedAt),
      );
      await pumpEventQueue();

      expect(bloc.state.isFull, isTrue);
      expect(content(), 'full');
      expect(bloc.state.entity?.publishedAt, publishedAt);
    },
  );

  test(
    'a failed sendNotification preserves FullNotice.loaded and FullNotice.failed (N4)',
    () async {
      bloc
        ..add(const NoticeEvent.sendNotification())
        ..add(const NoticeEvent.getFull());
      await pumpEventQueue();

      repo.full.single.complete(_notice('full'));
      await pumpEventQueue();
      expect(bloc.state.isFull, isTrue);

      repo.send.single.completeError(StateError('send failed'));
      await pumpEventQueue();
      expect(bloc.state.isFull, isTrue);
      expect(content(), 'full');

      // Also preserves FullNotice.failed when getFull failed before sendNotification finishes.
      final bloc2 = NoticeBloc(
        repo,
        MockAnalyticsRepository(),
        initial: _notice('feed'),
      );
      addTearDown(bloc2.close);
      bloc2
        ..add(const NoticeEvent.sendNotification())
        ..add(const NoticeEvent.getFull());
      await pumpEventQueue();

      repo.full.last.completeError(StateError('full failed'));
      await pumpEventQueue();
      expect(bloc2.state.isFullFailed, isTrue);

      repo.send.last.completeError(StateError('send failed'));
      await pumpEventQueue();
      expect(bloc2.state.isFullFailed, isTrue);
    },
  );

  test(
    'a failed delete preserves full-language status and concurrent bookmark/reaction changes',
    () async {
      repo.deferDelete = true;
      bloc.add(const NoticeEvent.getFull());
      await pumpEventQueue();
      repo.full.single.complete(_notice('full'));
      await pumpEventQueue();
      expect(bloc.state.isFull, isTrue);

      bloc.add(const NoticeEvent.delete());
      await pumpEventQueue();
      bloc
        ..add(const NoticeEvent.setBookmark(true))
        ..add(const NoticeEvent.addReaction(NoticeReaction.like));
      await pumpEventQueue();

      repo.deletes.single.completeError(StateError('delete failed'));
      await pumpEventQueue();

      expect(bloc.state.isFull, isTrue);
      expect(content(), 'full');
      expect(bloc.state.entity?.isBookmarked, isTrue);
      expect(bloc.state.entity?.reacted(NoticeReaction.like), isTrue);
    },
  );

  test(
    'a failed sendNotification on a non-full notice preserves concurrent bookmark changes and rolls back publishedAt',
    () async {
      final originalPublishedAt = bloc.state.entity!.publishedAt;
      bloc.add(const NoticeEvent.sendNotification());
      await pumpEventQueue();

      bloc.add(const NoticeEvent.setBookmark(true));
      await pumpEventQueue();

      repo.send.single.completeError(StateError('send failed'));
      await pumpEventQueue();

      expect(bloc.state.isFull, isFalse);
      expect(bloc.state.entity?.isBookmarked, isTrue);
      expect(bloc.state.entity?.publishedAt, originalPublishedAt);
    },
  );

  test(
    'sending a notification on a full notice keeps isFull true so reactions do not trigger single-language refresh',
    () async {
      bloc.add(const NoticeEvent.getFull());
      await pumpEventQueue();
      repo.full.single.complete(_notice('full'));
      await pumpEventQueue();
      expect(bloc.state.isFull, isTrue);

      bloc.add(const NoticeEvent.sendNotification());
      await pumpEventQueue();
      expect(bloc.state.isFull, isTrue);

      bloc.add(const NoticeEvent.addReaction(NoticeReaction.like));
      await pumpEventQueue();
      expect(repo.single, isEmpty);

      final publishedAt = DateTime(2020);
      repo.send.single.complete(
        _notice('single-send').copyWith(publishedAt: publishedAt),
      );
      await pumpEventQueue();

      expect(bloc.state.isFull, isTrue);
      expect(content(), 'full');
      expect(bloc.state.entity?.publishedAt, publishedAt);
      expect(bloc.state.entity?.reacted(NoticeReaction.like), isTrue);
    },
  );
}
