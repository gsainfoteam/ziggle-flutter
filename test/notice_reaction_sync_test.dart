import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/modules/core/data/repositories/mock_analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_cubit.dart';

class _Repository extends Fake implements NoticeRepository {
  _Repository(this.notice);

  NoticeEntity notice;
  int refreshAttempts = 0;
  bool failAdd = false;
  bool failRemove = false;
  bool failRefresh = true;
  Completer<NoticeEntity>? addGate;
  Completer<void>? bookmarkGate;
  final callLog = <String>[];

  @override
  Future<NoticeEntity> addReaction(int id, String emoji) async {
    callLog.add('add:$emoji');
    if (addGate != null) return addGate!.future;
    if (failAdd) throw StateError('add failed');
    return notice = notice.addReaction(NoticeReaction.like);
  }

  @override
  Future<NoticeEntity> removeReaction(int id, String emoji) async {
    callLog.add('remove:$emoji');
    if (failRemove) throw StateError('remove failed');
    return notice = notice.removeReaction(NoticeReaction.like);
  }

  @override
  Future<void> setBookmark(int id, bool bookmarked) async {
    callLog.add('bookmark:$bookmarked');
    if (bookmarkGate != null) await bookmarkGate!.future;
    notice = notice.copyWith(isBookmarked: bookmarked);
  }

  @override
  Future<void> deleteNotice(int id) async {
    callLog.add('delete:$id');
  }

  @override
  Future<NoticeEntity> sendNotification(int id) async {
    callLog.add('send:$id');
    return notice = notice.copyWith(publishedAt: DateTime(2020));
  }

  @override
  Future<NoticeEntity> getNotice(
    int id, {
    bool isViewed = false,
    bool getAllLanguages = false,
    Language? lang,
  }) async {
    refreshAttempts++;
    if (failRefresh) throw StateError('refresh failed');
    return notice;
  }
}

void main() {
  for (final active in [false, true]) {
    test(
      'a failed refresh keeps the saved reaction with active=$active',
      () async {
        const like = NoticeReaction.like;
        final initial = NoticeEntity.fromId(42);
        final original = active ? initial.addReaction(like) : initial;
        final repository = _Repository(original);
        final bloc = NoticeBloc(
          repository,
          MockAnalyticsRepository(),
          initial: original,
        );
        final changes = <bool>[];
        final subscription = V5FeedCubit.reactionChanges.listen((change) {
          changes.add(
            change.reactions.any(
              (reaction) => reaction.emoji == like.emoji && reaction.isReacted,
            ),
          );
        });
        addTearDown(subscription.cancel);
        addTearDown(bloc.close);

        bloc.add(
          active
              ? const NoticeEvent.removeReaction(like)
              : const NoticeEvent.addReaction(like),
        );
        await pumpEventQueue();

        expect(repository.refreshAttempts, 1);
        expect(bloc.state.entity?.reacted(like), !active);
        expect(changes, [!active, !active]);
      },
    );
  }

  test(
    'failed reaction keeps entity intact and restores original reactions without stalling on error',
    () async {
      const like = NoticeReaction.like;
      final original = NoticeEntity.fromId(42);
      final repository = _Repository(original)..failAdd = true;
      final bloc = NoticeBloc(
        repository,
        MockAnalyticsRepository(),
        initial: original,
      );
      addTearDown(bloc.close);

      final states = <NoticeState>[];
      final sub = bloc.stream.listen(states.add);
      addTearDown(sub.cancel);

      bloc.add(const NoticeEvent.addReaction(like));
      await pumpEventQueue();

      expect(states.any((s) => s.mapOrNull(error: (_) => true) == true), isTrue);
      // Every emitted state preserves a non-null entity so detail never falls back to a loader.
      expect(states.every((s) => s.entity != null), isTrue);
      expect(bloc.state.isLoaded, isTrue);
      expect(bloc.state.entity?.reacted(like), isFalse);
    },
  );

  test(
    'rapid add then remove serializes mutations so a late add response cannot overwrite remove',
    () async {
      const like = NoticeReaction.like;
      final original = NoticeEntity.fromId(42);
      final addGate = Completer<NoticeEntity>();
      final repository = _Repository(original)
        ..addGate = addGate
        ..failRefresh = false;
      final bloc = NoticeBloc(
        repository,
        MockAnalyticsRepository(),
        initial: original,
      );
      addTearDown(bloc.close);

      final changes = <bool>[];
      final sub = V5FeedCubit.reactionChanges.listen((change) {
        changes.add(
          change.reactions.any((r) => r.emoji == like.emoji && r.isReacted),
        );
      });
      addTearDown(sub.cancel);

      bloc.add(const NoticeEvent.addReaction(like));
      bloc.add(const NoticeEvent.removeReaction(like));
      await pumpEventQueue();

      // Remove must wait behind the in-flight add mutation.
      expect(repository.callLog, ['add:🔥']);

      // Complete the delayed add response.
      repository.notice = original.addReaction(like);
      addGate.complete(repository.notice);
      await pumpEventQueue();

      expect(repository.callLog, ['add:🔥', 'remove:🔥']);
      expect(bloc.state.entity?.reacted(like), isFalse);
      expect(changes.last, isFalse);
    },
  );

  test('rapid reactions that all fail restore the last saved reactions', () async {
    const like = NoticeReaction.like;
    const crying = NoticeReaction.crying;
    final original = NoticeEntity.fromId(42);
    final repository = _Repository(original)..failAdd = true;
    final bloc = NoticeBloc(
      repository,
      MockAnalyticsRepository(),
      initial: original,
    );
    addTearDown(bloc.close);

    bloc.add(const NoticeEvent.addReaction(crying));
    bloc.add(const NoticeEvent.addReaction(like));
    await pumpEventQueue();

    expect(repository.callLog, hasLength(2));
    expect(bloc.state.entity?.reacted(like), isFalse);
    expect(bloc.state.entity?.reacted(crying), isFalse);
  });

  test('a failed reaction keeps the ones saved before it', () async {
    const like = NoticeReaction.like;
    final original = NoticeEntity.fromId(42);
    final gate = Completer<NoticeEntity>();
    final repository = _Repository(original)
      ..addGate = gate
      ..failRemove = true;
    final bloc = NoticeBloc(
      repository,
      MockAnalyticsRepository(),
      initial: original,
    );
    addTearDown(bloc.close);

    bloc.add(const NoticeEvent.addReaction(like));
    bloc.add(const NoticeEvent.removeReaction(like));
    await pumpEventQueue();
    gate.complete(original.addReaction(like));
    await pumpEventQueue();

    expect(repository.callLog, ['add:🔥', 'remove:🔥']);
    expect(bloc.state.entity?.reacted(like), isTrue);
  });

  test(
    'bookmark save completing after NoticeBloc closes still broadcasts change',
    () async {
      final original = NoticeEntity.fromId(42);
      final gate = Completer<void>();
      final repository = _Repository(original)..bookmarkGate = gate;
      final bloc = NoticeBloc(
        repository,
        MockAnalyticsRepository(),
        initial: original,
      );

      final broadcasts = <V5BookmarkChange>[];
      final sub = V5FeedCubit.bookmarkChanges.listen(broadcasts.add);
      addTearDown(sub.cancel);

      final save = bloc.toggleBookmark();
      await pumpEventQueue();
      await bloc.close();

      gate.complete();
      await save;
      await pumpEventQueue();

      expect(broadcasts, hasLength(1));
      expect(broadcasts.single.id, 42);
      expect(broadcasts.single.bookmarked, isTrue);
    },
  );

  test('delete and sendNotification broadcast deleted and updated notices', () async {
    final original = NoticeEntity.fromId(42);
    final repository = _Repository(original);
    final bloc = NoticeBloc(
      repository,
      MockAnalyticsRepository(),
      initial: original,
    );
    addTearDown(bloc.close);

    final deleted = <int>[];
    final updated = <NoticeEntity>[];
    final dSub = V5FeedCubit.deletedNotices.listen(deleted.add);
    final uSub = V5FeedCubit.updatedNotices.listen(updated.add);
    addTearDown(dSub.cancel);
    addTearDown(uSub.cancel);

    bloc.add(const NoticeEvent.sendNotification());
    await pumpEventQueue();
    expect(updated.map((n) => n.id), [42]);

    bloc.add(const NoticeEvent.delete());
    await pumpEventQueue();
    expect(deleted, [42]);
  });
}
