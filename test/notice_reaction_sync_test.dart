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

  @override
  Future<NoticeEntity> addReaction(int id, String emoji) async =>
      notice = notice.addReaction(NoticeReaction.like);

  @override
  Future<NoticeEntity> removeReaction(int id, String emoji) async =>
      notice = notice.removeReaction(NoticeReaction.like);

  @override
  Future<NoticeEntity> getNotice(
    int id, {
    bool isViewed = false,
    bool getAllLanguages = false,
    Language? lang,
  }) async {
    refreshAttempts++;
    throw StateError('refresh failed');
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
}
