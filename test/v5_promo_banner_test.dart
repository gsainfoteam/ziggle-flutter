import 'dart:io';

import 'package:amplitude_flutter/events/base_event.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_toast.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/route_entrance.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/data/repositories/amplitude_analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/enums/event_type.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_detail_page.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_promo_banner.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/modules/user/domain/repositories/user_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/gen/strings.g.dart';

class _RecordingAnalytics implements AnalyticsRepository {
  final logged = <(EventType, AnalyticsEvent)>[];

  @override
  void logChangeUser(UserEntity? user) {}

  @override
  void logEvent(EventType type, AnalyticsEvent event) {
    logged.add((type, event));
  }

  @override
  void logScreen(String screenName) {}
}

class _UserRepo extends Fake implements UserRepository {
  @override
  Stream<UserEntity?> get me => const Stream.empty();
  @override
  Future<UserEntity?> refetchMe() async => null;
}

class _UserBloc extends UserBloc {
  _UserBloc() : super(_UserRepo(), _RecordingAnalytics());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _RecordingAnalytics analytics;
  late _UserBloc userBloc;

  setUpAll(() async {
    await LocaleSettings.setLocale(AppLocale.ko);
  });

  setUp(() async {
    await sl.reset();
    V5PromoBanner.resetFallbackCounter();
    analytics = _RecordingAnalytics();
    userBloc = _UserBloc();
    sl
      ..registerSingleton<AnalyticsRepository>(analytics)
      ..registerSingleton<V5PromoRepository>(V5PromoRepository.inMemory());
  });

  tearDown(() async {
    await userBloc.close();
    await sl.reset();
  });

  test('V5PromoRepository alternates Pot-G and Bbosong and persists across Hive reopen', () async {
    final dir = await Directory.systemTemp.createTemp('ziggle_v5_promo_test');
    addTearDown(() async {
      await Hive.deleteFromDisk();
      await dir.delete(recursive: true);
    });
    Hive.init(dir.path);

    final repo = V5PromoRepository();
    await repo.init();
    expect(repo.takeNextService(), V5PromoService.potg);
    expect(repo.takeNextService(), V5PromoService.bbosong);
    expect(repo.takeNextService(), V5PromoService.potg);

    await Hive.close();

    final reopened = V5PromoRepository();
    await reopened.init();
    expect(reopened.takeNextService(), V5PromoService.bbosong);
    expect(reopened.takeNextService(), V5PromoService.potg);
  });

  testWidgets('logs impression only when scrolled into view, once, and launches service URL on tap', (
    tester,
  ) async {
    final tracked = <BaseEvent>[];
    final amplitude = AmplitudeAnalyticsRepository.forTesting(
      tracked.add,
      isV5: () => true,
    );
    sl
      ..unregister<AnalyticsRepository>()
      ..registerSingleton<AnalyticsRepository>(amplitude);

    final launchedUrls = <String>[];
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    tester.view
      ..physicalSize = const Size(393, 852) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              controller: scrollController,
              child: Column(
                children: [
                  const SizedBox(height: 1400),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: V5PromoBanner(
                      service: V5PromoService.potg,
                      noticeId: 77,
                      scrollController: scrollController,
                      onLaunchUrl: (url) async {
                        launchedUrls.add(url);
                        return true;
                      },
                    ),
                  ),
                  const SizedBox(height: 200),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Banner is off-screen below the fold: no impression logged yet.
    expect(tracked, isEmpty);

    // Scroll until the banner enters the viewport.
    scrollController.jumpTo(scrollController.position.maxScrollExtent);
    await tester.pumpAndSettle();

    expect(tracked, hasLength(1));
    expect(tracked.single.eventType, 'view_v5_promo_banner_impression');
    expect(tracked.single.eventProperties, {
      'service': 'potg',
      'notice_id': 77,
      'uiMode': 'v5',
    });

    // Additional scroll movements do not duplicate impression.
    scrollController.jumpTo(scrollController.position.maxScrollExtent - 20);
    await tester.pump();
    expect(tracked, hasLength(1));

    // Tapping logs click event and opens Pot-G URL.
    await tester.tap(find.byType(V5PromoBanner));
    await tester.pump(const Duration(milliseconds: 150));
    expect(tracked, hasLength(2));
    expect(tracked.last.eventType, 'click_v5_promo_banner_click');
    expect(tracked.last.eventProperties, {
      'service': 'potg',
      'notice_id': 77,
      'uiMode': 'v5',
    });
    expect(launchedUrls, ['https://pot-g.gistory.me']);
  });

  testWidgets('Bbosong banner renders cleanly at 320px width and opens Bbosong URL', (
    tester,
  ) async {
    final launchedUrls = <String>[];
    tester.view
      ..physicalSize = const Size(320, 568) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: V5PromoBanner(
                service: V5PromoService.bbosong,
                noticeId: 88,
                onLaunchUrl: (url) async {
                  launchedUrls.add(url);
                  return true;
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('뽀송'), findsOneWidget);
    expect(find.text('세탁실, 가기 전에 확인해요'), findsOneWidget);

    expect(
      analytics.logged.where((e) => e.$2.name == 'v5_promo_banner_impression'),
      hasLength(1),
    );

    await tester.tap(find.byType(V5PromoBanner));
    await tester.pump(const Duration(milliseconds: 150));
    expect(launchedUrls, ['https://bbosong.gistory.me']);
    final clicks = analytics.logged
        .where((e) => e.$2.name == 'v5_promo_banner_click')
        .toList();
    expect(clicks, hasLength(1));
    expect(clicks.single.$2.parameters, {'service': 'bbosong', 'notice_id': 88});
  });

  testWidgets('V5DetailContent alternates service per open, stays fixed on rebuild, and hides in preview', (
    tester,
  ) async {
    final notice = NoticeEntity.mock(
      createdAt: DateTime(2026, 12, 25, 10, 0),
      title: '테스트 공지',
      content: '짧은 본문',
    );

    Widget buildDetail({required Key key, bool preview = false}) =>
        TranslationProvider(
          child: BlocProvider<UserBloc>.value(
            value: userBloc,
            child: MaterialApp(
              home: Scaffold(
                body: RouteEntrance(
                  animation: const AlwaysStoppedAnimation(0.0),
                  child: V5DetailContent(
                    key: key,
                    notice: notice,
                    preview: preview,
                  ),
                ),
              ),
            ),
          ),
        );

    // 1st open -> Pot-G
    tester.view
      ..physicalSize = const Size(393, 1400) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    const firstKey = ValueKey('detail-1');
    await tester.pumpWidget(buildDetail(key: firstKey));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(V5PromoBanner), findsOneWidget);
    expect(
      tester.widget<V5PromoBanner>(find.byType(V5PromoBanner)).service,
      V5PromoService.potg,
    );

    // Rebuilding the same detail instance does NOT alternate the banner.
    await tester.pumpWidget(buildDetail(key: firstKey));
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      tester.widget<V5PromoBanner>(find.byType(V5PromoBanner)).service,
      V5PromoService.potg,
    );

    // 2nd open -> Bbosong
    await tester.pumpWidget(buildDetail(key: const ValueKey('detail-2')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      tester.widget<V5PromoBanner>(find.byType(V5PromoBanner)).service,
      V5PromoService.bbosong,
    );

    // Preview mode hides promo banner completely.
    await tester.pumpWidget(
      buildDetail(key: const ValueKey('detail-preview'), preview: true),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(V5PromoBanner), findsNothing);
  });

  testWidgets('grows cleanly at 200% text scale and logs impression after horizontal route entrance', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(393, 852) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2.0),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    PageRouteBuilder<void>(
                      transitionDuration: const Duration(milliseconds: 300),
                      pageBuilder: (_, _, _) => const Scaffold(
                        body: Padding(
                          padding: EdgeInsets.all(18),
                          child: V5PromoBanner(
                            service: V5PromoService.potg,
                            noticeId: 99,
                          ),
                        ),
                      ),
                      transitionsBuilder: (_, animation, _, child) =>
                          SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(1, 0),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                    ),
                  );
                },
                child: const Text('PUSH'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('PUSH'));
    await tester.pump();
    // On the initial offstage build frame, no impression is logged.
    expect(
      analytics.logged.where((e) => e.$2.name == 'v5_promo_banner_impression'),
      isEmpty,
    );
    // Mid-transition (16ms/300ms), the route is still sliding in from the right,
    // so no impression is logged yet.
    await tester.pump(const Duration(milliseconds: 16));
    expect(
      analytics.logged.where((e) => e.$2.name == 'v5_promo_banner_impression'),
      isEmpty,
    );

    // Once the entrance animation finishes, impression fires once with zero overflow.
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(V5PromoBanner)).height,
      greaterThan(96),
    );
    expect(find.text('팟쥐'), findsOneWidget);
    expect(find.text('택시 같이 탈 사람을 모아요'), findsOneWidget);
    expect(find.text('시간과 목적지가 맞는 택시팟을 찾아요'), findsOneWidget);
    expect(
      analytics.logged.where((e) => e.$2.name == 'v5_promo_banner_impression'),
      hasLength(1),
    );
  });

  test('all four locales define v5.promo strings', () async {
    for (final locale in AppLocale.values) {
      final p = (await locale.build()).v5.promo;
      expect(p.potgName, isNotEmpty);
      expect(p.potgTitle, isNotEmpty);
      expect(p.potgDesc, isNotEmpty);
      expect(p.bbosongName, isNotEmpty);
      expect(p.bbosongTitle, isNotEmpty);
      expect(p.bbosongDesc, isNotEmpty);
    }
  });

  testWidgets(
    'V5PromoBanner shows linkOpenFailed toast when url launch returns false or throws PlatformException',
    (tester) async {
      addTearDown(V5Toast.dismiss);

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: V5PromoBanner(
                service: V5PromoService.potg,
                noticeId: 1,
                onLaunchUrl: (_) async => false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(V5PromoBanner));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(V5Toast, t.v5.linkOpenFailed),
        findsOneWidget,
      );
      V5Toast.dismiss();

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: V5PromoBanner(
                service: V5PromoService.bbosong,
                noticeId: 2,
                onLaunchUrl: (_) async =>
                    throw PlatformException(code: 'ACTIVITY_NOT_FOUND'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(V5PromoBanner));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(V5Toast, t.v5.linkOpenFailed),
        findsOneWidget,
      );
    },
  );
}
