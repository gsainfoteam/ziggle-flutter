import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_haptics.dart';
import 'package:ziggle/app/modules/core/data/repositories/mock_analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/data/models/author_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_model.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_list_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_category.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_copy_link_repository.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_share_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/cubit/copy_link_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/cubit/share_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_detail_actions.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_page.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/modules/user/domain/repositories/user_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/gen/strings.g.dart';

class _Users extends Fake implements UserRepository {}

class _UserBloc extends UserBloc {
  _UserBloc() : super(_Users(), sl()) {
    emit(
      UserState.done(
        UserEntity(
          uuid: 'reader',
          name: 'Kim',
          email: '',
          studentId: null,
          consent: DateTime(2026),
        ),
      ),
    );
  }
}

class _LoggedOutUserBloc extends UserBloc {
  _LoggedOutUserBloc() : super(_Users(), sl());
}

class _Repo extends Fake
    implements
        NoticeRepository,
        NoticeShareRepository,
        NoticeCopyLinkRepository {
  late NoticeEntity notice;
  bool failBookmark = false;

  @override
  Future<NoticeListEntity> getNotices({
    int? offset,
    int? limit,
    String? search,
    List<String> tags = const [],
    NoticeType type = NoticeType.all,
    String? groupId,
    String? authorId,
  }) async => NoticeListEntity(total: 1, list: [notice]);

  @override
  Future<NoticeEntity> getNotice(
    int id, {
    bool isViewed = false,
    bool getAllLanguages = false,
    Language? lang,
  }) async => notice;

  @override
  Future<NoticeEntity> addReaction(int id, String emoji) async =>
      notice = notice.addReaction(
        NoticeReaction.values.singleWhere((r) => r.emoji == emoji),
      );

  @override
  Future<NoticeEntity> removeReaction(int id, String emoji) async =>
      notice = notice.removeReaction(
        NoticeReaction.values.singleWhere((r) => r.emoji == emoji),
      );

  @override
  Future<void> setBookmark(int id, bool bookmarked) async {
    if (failBookmark) throw StateError('offline');
    notice = notice.copyWith(isBookmarked: bookmarked);
  }

  @override
  Future<bool> copyLink(NoticeEntity notice) async => true;
}

void main() {
  late _Repo repo;
  late List<String> haptics;
  const hapticsChannel = MethodChannel('ziggle/haptics');

  setUpAll(() async {
    await LocaleSettings.setLocale(AppLocale.ko);
    LocaleSettings.setPluralResolver(
      locale: AppLocale.ko,
      cardinalResolver: (n, {few, many, one, other, two, zero}) =>
          other ?? '$n',
    );
  });

  setUp(() async {
    haptics = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add('${call.arguments}');
          }
          return null;
        });
    // Default: simulate missing native plugin inside FakeAsync (null ByteData
    // makes StandardMethodCodec throw MissingPluginException synchronously
    // without blocking on the real engine event loop).
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(hapticsChannel.name, (_) async => null);
    sl.registerSingleton<AnalyticsRepository>(MockAnalyticsRepository());
    repo = _Repo()
      ..notice = NoticeModel(
        id: 1,
        views: 1,
        createdAt: DateTime.now(),
        title: '안내',
        content: '<p>본문</p>',
        reactions: const [],
        author: const AuthorModel(name: '인포팀', uuid: 'author'),
        category: NoticeCategory.etc,
        publishedAt: DateTime.now(),
      );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(hapticsChannel.name, null);
    await sl.reset();
  });

  testWidgets('detail footer dispatches expected haptics for reactions, bookmark, copy and error', (
    tester,
  ) async {
    final bloc = NoticeBloc(repo, sl(), initial: repo.notice);
    addTearDown(bloc.close);
    await tester.pumpWidget(
      TranslationProvider(
        child: MultiBlocProvider(
          providers: [
            BlocProvider<UserBloc>(create: (_) => _UserBloc()),
            BlocProvider<NoticeBloc>.value(value: bloc),
            BlocProvider(create: (_) => ShareCubit(repo)),
            BlocProvider(create: (_) => CopyLinkCubit(repo)),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: BlocBuilder<NoticeBloc, NoticeState>(
                builder: (context, state) =>
                    V5DetailActions(notice: state.entity!),
              ),
            ),
          ),
        ),
      ),
    );

    final like = find.bySemanticsIdentifier('notice.detail.reaction.like');
    await tester.tap(like);
    await tester.pumpAndSettle();
    await tester.tap(like);
    await tester.pumpAndSettle();

    final emoji = find.bySemanticsIdentifier(
      'notice.detail.reaction.surprised',
    );
    await tester.tap(emoji);
    await tester.pumpAndSettle();

    final bookmark = find.bySemanticsIdentifier('notice.detail.bookmark');
    await tester.tap(bookmark);
    await tester.pumpAndSettle();

    final copy = find.bySemanticsIdentifier('notice.detail.copy');
    await tester.tap(copy);
    await tester.pumpAndSettle();

    repo.failBookmark = true;
    await tester.tap(bookmark);
    await tester.pumpAndSettle();

    expect(haptics, [
      'HapticFeedbackType.mediumImpact', // fire on
      'HapticFeedbackType.lightImpact', // fire off
      'HapticFeedbackType.lightImpact', // emoji reaction
      'HapticFeedbackType.lightImpact', // bookmark toggle
      'HapticFeedbackType.mediumImpact', // copy link success
      'HapticFeedbackType.lightImpact', // bookmark tap
      'HapticFeedbackType.heavyImpact', // bookmark API error
    ]);
  });

  testWidgets('category tab switch triggers selectionClick only when changing tab', (
    tester,
  ) async {
    final cubit = V5FeedCubit(repo);
    addTearDown(cubit.close);
    await cubit.load(V5List.feed);
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: BlocProvider.value(value: cubit, child: const V5FeedPage()),
          ),
        ),
      ),
    );

    await tester.tap(find.text('전체'));
    await tester.pump();
    expect(haptics, isEmpty);

    await tester.tap(find.text('모집'));
    await tester.pumpAndSettle();
    expect(haptics, ['HapticFeedbackType.selectionClick']);
  });

  group('ziggle/haptics channel', () {
    testWidgets('uses native playFlame when supported and stopFlame + lightImpact on off', (
      tester,
    ) async {
      final channelCalls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(hapticsChannel, (call) async {
            channelCalls.add(call.method);
            if (call.method == 'playFlame') return true;
            return null;
          });

      await V5Haptics.prepareFlame();
      await V5Haptics.fire(true);
      expect(channelCalls, ['prepareFlame', 'playFlame']);
      expect(haptics, isEmpty);

      await V5Haptics.fire(false);
      expect(channelCalls, ['prepareFlame', 'playFlame', 'stopFlame']);
      expect(haptics, ['HapticFeedbackType.lightImpact']);
    });

    testWidgets('falls back to mediumImpact when plugin is missing, returns false, or throws', (
      tester,
    ) async {
      // Missing plugin (null wire reply -> MissingPluginException).
      await V5Haptics.fire(true);
      expect(haptics, ['HapticFeedbackType.mediumImpact']);

      // Completely unregistered channel on real engine event loop.
      haptics.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(hapticsChannel.name, null);
      await tester.runAsync(() => V5Haptics.fire(true));
      expect(haptics, ['HapticFeedbackType.mediumImpact']);

      // Native returns false (e.g. hardware does not support Core Haptics).
      haptics.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(hapticsChannel, (call) async {
            if (call.method == 'playFlame') return false;
            return null;
          });
      await V5Haptics.fire(true);
      expect(haptics, ['HapticFeedbackType.mediumImpact']);

      // Native throws PlatformException.
      haptics.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(hapticsChannel, (call) async {
            if (call.method == 'playFlame') {
              throw PlatformException(code: 'engine_error');
            }
            return null;
          });
      await V5Haptics.fire(true);
      expect(haptics, ['HapticFeedbackType.mediumImpact']);
    });

    testWidgets('rapid on/off ignores stale playFlame fallback after stop', (
      tester,
    ) async {
      final pendingPlay = Completer<bool>();
      final events = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(hapticsChannel, (call) async {
            events.add(call.method);
            if (call.method == 'playFlame') return pendingPlay.future;
            return null;
          });

      final onFuture = V5Haptics.fire(true);
      final offFuture = V5Haptics.fire(false);
      await offFuture;
      pendingPlay.complete(false);
      await onFuture;

      expect(events, ['playFlame', 'stopFlame']);
      expect(haptics, ['HapticFeedbackType.lightImpact']);
    });

    testWidgets('detail flame button warms up on tapDown and silences unauthenticated taps', (
      tester,
    ) async {
      final channelCalls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(hapticsChannel, (call) async {
            channelCalls.add(call.method);
            if (call.method == 'playFlame') return true;
            return null;
          });

      // Logged-in detail page: prepareFlame on tapDown -> playFlame on tap,
      // then stopFlame + lightImpact on turning off (no prepareFlame when already liked).
      final bloc = NoticeBloc(repo, sl(), initial: repo.notice);
      addTearDown(bloc.close);
      await tester.pumpWidget(
        TranslationProvider(
          child: MultiBlocProvider(
            providers: [
              BlocProvider<UserBloc>(create: (_) => _UserBloc()),
              BlocProvider<NoticeBloc>.value(value: bloc),
              BlocProvider(create: (_) => ShareCubit(repo)),
              BlocProvider(create: (_) => CopyLinkCubit(repo)),
            ],
            child: MaterialApp(
              key: const ValueKey('detail-auth'),
              home: Scaffold(
                body: BlocBuilder<NoticeBloc, NoticeState>(
                  builder: (context, state) =>
                      V5DetailActions(notice: state.entity!),
                ),
              ),
            ),
          ),
        ),
      );

      final detailLike = find.bySemanticsIdentifier(
        'notice.detail.reaction.like',
      );
      await tester.tap(detailLike);
      await tester.pumpAndSettle();
      expect(channelCalls, ['prepareFlame', 'playFlame']);
      expect(haptics, isEmpty);

      channelCalls.clear();
      await tester.tap(detailLike);
      await tester.pumpAndSettle();
      expect(channelCalls, ['stopFlame']);
      expect(haptics, ['HapticFeedbackType.lightImpact']);
    });

    testWidgets('unauthenticated detail flame tap emits no native calls or haptics', (
      tester,
    ) async {
      final channelCalls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(hapticsChannel, (call) async {
            channelCalls.add(call.method);
            if (call.method == 'playFlame') return true;
            return null;
          });

      final loggedOutBloc = NoticeBloc(repo, sl(), initial: repo.notice);
      addTearDown(loggedOutBloc.close);
      await tester.pumpWidget(
        TranslationProvider(
          child: MultiBlocProvider(
            providers: [
              BlocProvider<UserBloc>(create: (_) => _LoggedOutUserBloc()),
              BlocProvider<NoticeBloc>.value(value: loggedOutBloc),
              BlocProvider(create: (_) => ShareCubit(repo)),
              BlocProvider(create: (_) => CopyLinkCubit(repo)),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: BlocBuilder<NoticeBloc, NoticeState>(
                  builder: (context, state) =>
                      V5DetailActions(notice: state.entity!),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(
        find.bySemanticsIdentifier('notice.detail.reaction.like'),
      );
      await tester.pumpAndSettle();
      expect(channelCalls, isEmpty);
      expect(haptics, isEmpty);
    });

    testWidgets('feed card flame button warms up on tapDown and plays/stops via channel', (
      tester,
    ) async {
      final channelCalls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(hapticsChannel, (call) async {
            channelCalls.add(call.method);
            if (call.method == 'playFlame') return true;
            return null;
          });

      final cubit = V5FeedCubit(repo);
      addTearDown(cubit.close);
      await cubit.load(V5List.feed);
      await tester.pumpWidget(
        TranslationProvider(
          child: MultiBlocProvider(
            providers: [
              BlocProvider<UserBloc>(create: (_) => _UserBloc()),
              BlocProvider<V5FeedCubit>.value(value: cubit),
              BlocProvider(create: (_) => ShareCubit(repo)),
            ],
            child: const MaterialApp(home: Scaffold(body: V5FeedPage())),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final cardLike = find.bySemanticsIdentifier('notice.card.1.like');
      await tester.tap(cardLike);
      await tester.pumpAndSettle();
      expect(channelCalls, ['prepareFlame', 'playFlame']);
      expect(haptics, isEmpty);

      channelCalls.clear();
      await tester.tap(cardLike);
      await tester.pumpAndSettle();
      expect(channelCalls, ['stopFlame']);
      expect(haptics, ['HapticFeedbackType.lightImpact']);
    });
  });
}
