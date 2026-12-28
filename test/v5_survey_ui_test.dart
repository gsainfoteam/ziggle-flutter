import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/domain/v5_survey_config.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_flame_icon.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_survey_banner.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_survey_sheet.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_toast.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/event_type.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_list_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_page.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';
import 'package:ziggle/app/modules/user/data/repositories/v5_survey_repository.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/modules/user/presentation/v5/v5_profile_page.dart';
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

class _Settings extends Fake implements HiveSettingRepository {
  @override
  bool useV5 = true;
  @override
  bool v5PromptShown = true;
  @override
  Future<void> setUseV5(bool enabled) async => useV5 = enabled;
}

class _NoticeRepo extends Fake implements NoticeRepository {
  _NoticeRepo([this.notices = const []]);
  final List<NoticeEntity> notices;

  @override
  Future<NoticeListEntity> getNotices({
    int? offset,
    int? limit,
    String? search,
    List<String> tags = const [],
    NoticeType type = NoticeType.all,
    String? groupId,
    String? authorId,
  }) async => NoticeListEntity(total: notices.length, list: notices);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DateTime currentNow;
  late _Settings settings;
  late _RecordingAnalytics analytics;
  late V5SurveyRepository surveyRepo;

  setUpAll(() async {
    await LocaleSettings.setLocale(AppLocale.ko);
  });

  setUp(() async {
    await sl.reset();
    currentNow = DateTime(2026, 12, 10, 12, 0);
    settings = _Settings();
    analytics = _RecordingAnalytics();
    surveyRepo = V5SurveyRepository.inMemory(now: () => currentNow);
    sl
      ..registerSingleton<HiveSettingRepository>(settings)
      ..registerSingleton<AnalyticsRepository>(analytics)
      ..registerSingleton<V5SurveyRepository>(surveyRepo);
  });

  tearDown(() async {
    await sl.reset();
  });

  Future<void> pumpLauncher(
    WidgetTester tester,
    Future<void> Function(BuildContext) onOpen, {
    Size surface = const Size(393, 852),
    double textScale = 1.0,
    double viewInsetsBottom = 0,
  }) async {
    await tester.binding.setSurfaceSize(surface);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              viewInsets: EdgeInsets.only(bottom: viewInsetsBottom),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => onOpen(context),
                  child: const Text('OPEN'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'v5_home survey progresses through old-reason expansion, rapid double tap guard, comment normalization, and completion',
    (tester) async {
      // Simulate 8 days since first v5 launch.
      currentNow = DateTime(2026, 12, 1, 12, 0);
      await surveyRepo.recordV5Session(useV5: true);
      currentNow = DateTime(2026, 12, 9, 12, 0);

      await pumpLauncher(
        tester,
        (ctx) => showV5FeedbackSurveySheet(
          ctx,
          survey: V5SurveyType.home,
          entry: V5SurveyEntry.banner,
          forceOldFirst: true,
          submissionIdOverride: 'sub-home-1',
        ),
      );

      expect(find.text('1 / 4'), findsOneWidget);
      expect(find.text('공지를 훑어보기에\n어느 쪽이 더 편했나요?'), findsOneWidget);

      // Verify oldFirst=true puts "이전 UI" on the left of "새 UI".
      expect(
        tester.getRect(find.text('이전 UI')).left,
        lessThan(tester.getRect(find.text('새 UI')).left),
      );

      // Q1: tap "이전 UI" -> expands reason chips and "다음" button without advancing.
      await tester.tap(find.text('이전 UI'));
      await tester.pumpAndSettle();
      expect(find.text('새 UI에서 어떤 점이 아쉬웠나요?'), findsOneWidget);
      expect(find.text('사진이 작아요'), findsOneWidget);
      expect(find.text('다음'), findsOneWidget);

      // Select 2 reasons and confirm "다음".
      await tester.ensureVisible(find.text('사진이 작아요'));
      await tester.tap(find.text('사진이 작아요'));
      await tester.tap(find.text('익숙하지 않아요'));
      await tester.pump();
      await tester.ensureVisible(find.text('다음'));
      await tester.tap(find.text('다음'));
      await tester.pumpAndSettle();

      // Q2: test rapid consecutive double-tap on "새 UI" does NOT skip Q3!
      expect(find.text('2 / 4'), findsOneWidget);
      await tester.tap(find.text('새 UI'));
      await tester.pump(const Duration(milliseconds: 30));
      await tester.tap(find.text('새 UI').last);
      await tester.pumpAndSettle();

      // Should now be on Q3 (NOT Q4!).
      expect(find.text('3 / 4'), findsOneWidget);
      expect(find.text('반응·공유 버튼은\n어느 쪽이 더 쓰기 편했나요?'), findsOneWidget);

      // Q3: select "이전 UI", then change mind to "비슷해요".
      await tester.tap(find.text('이전 UI'));
      await tester.pumpAndSettle();
      expect(find.text('버튼을 찾기 어려워요'), findsOneWidget);
      await tester.tap(find.text('비슷해요'));
      await tester.pumpAndSettle();

      // Q4: overall step. Submit disabled until choice picked.
      expect(find.text('4 / 4'), findsOneWidget);
      V5Button submitBtn() =>
          tester.widget<V5Button>(find.widgetWithText(V5Button, '보내기'));
      expect(submitBtn().onPressed, isNull);

      await tester.tap(find.text('새 UI를 계속 쓸래요'));
      await tester.pump();
      expect(submitBtn().onPressed, isNotNull);

      // Enter comment with leading/trailing spaces (>200 chars trimmed).
      await tester.enterText(find.byType(TextField), '   깔끔해요   ');
      await tester.tap(find.text('보내기'));
      await tester.pumpAndSettle();

      // Completion screen uses V5FlameIcon (size 30), never text emoji.
      expect(find.text('답변을 잘 받았어요'), findsOneWidget);
      expect(find.text('🔥'), findsNothing);
      final flame = tester.widget<V5FlameIcon>(find.byType(V5FlameIcon));
      expect(flame.size, 30);
      expect(flame.active, isTrue);

      // Close completion screen -> must NOT emit surveyClosed!
      await tester.tap(find.text('닫기'));
      await tester.pumpAndSettle();
      expect(find.byType(V5FeedbackSurveySheet), findsNothing);
      expect(surveyRepo.isCompleted(V5SurveyType.home), isTrue);

      // Verify exact analytics sequence.
      expect(analytics.logged.map((e) => '${e.$1.name}_${e.$2.name}').toList(), [
        'action_survey_started',
        'action_survey_answered',
        'action_survey_answered',
        'action_survey_answered',
        'action_survey_answered',
        'action_survey_completed',
      ]);

      expect(analytics.logged[0].$2.parameters, {
        'survey': 'v5_home',
        'entry': 'banner',
        'v5Days': 8,
        'submissionId': 'sub-home-1',
      });
      expect(analytics.logged[1].$2.parameters, {
        'survey': 'v5_home',
        'entry': 'banner',
        'question': 'feed',
        'choice': 'old',
        'reasons': ['photo_small', 'unfamiliar'],
        'oldFirst': true,
        'v5Days': 8,
        'submissionId': 'sub-home-1',
      });
      expect(analytics.logged[2].$2.parameters, {
        'survey': 'v5_home',
        'entry': 'banner',
        'question': 'category',
        'choice': 'new',
        'oldFirst': true,
        'v5Days': 8,
        'submissionId': 'sub-home-1',
      });
      expect(analytics.logged[3].$2.parameters, {
        'survey': 'v5_home',
        'entry': 'banner',
        'question': 'detail_footer',
        'choice': 'same',
        'oldFirst': true,
        'v5Days': 8,
        'submissionId': 'sub-home-1',
      });
      expect(analytics.logged[4].$2.parameters, {
        'survey': 'v5_home',
        'entry': 'banner',
        'question': 'overall',
        'choice': 'keep_new',
        'comment': '깔끔해요',
        'v5Days': 8,
        'submissionId': 'sub-home-1',
      });
      expect(analytics.logged[4].$2.parameters.containsKey('oldFirst'), isFalse);
      expect(analytics.logged[5].$2.parameters, {
        'survey': 'v5_home',
        'entry': 'banner',
        'v5Days': 8,
        'submissionId': 'sub-home-1',
      });
    },
  );

  testWidgets(
    'v5_write Q3 confirm uses updated copy and reason codes (too_much, check_hard, summary_short, unfamiliar)',
    (tester) async {
      await pumpLauncher(
        tester,
        (ctx) => showV5FeedbackSurveySheet(
          ctx,
          survey: V5SurveyType.write,
          entry: V5SurveyEntry.profile,
          forceOldFirst: false,
          submissionIdOverride: 'sub-write-1',
        ),
      );

      // Q1 -> Q2 -> Q3
      await tester.tap(find.text('새 UI'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('새 UI'));
      await tester.pumpAndSettle();

      expect(find.text('3 / 4'), findsOneWidget);
      expect(find.text('발행 직전 확인 단계는\n어느 쪽이 더 나았나요?'), findsOneWidget);
      expect(find.text('주의사항과 발행할 내용을 한 화면에 모았어요.'), findsOneWidget);

      await tester.tap(find.text('이전 UI'));
      await tester.pumpAndSettle();
      expect(find.text('한 번에 볼 내용이 많아요'), findsOneWidget);
      expect(find.text('체크하기 번거로워요'), findsOneWidget);
      expect(find.text('요약이 부족해요'), findsOneWidget);
      expect(find.text('익숙하지 않아요'), findsOneWidget);

      await tester.ensureVisible(find.text('한 번에 볼 내용이 많아요'));
      await tester.tap(find.text('한 번에 볼 내용이 많아요'));
      await tester.ensureVisible(find.text('체크하기 번거로워요'));
      await tester.tap(find.text('체크하기 번거로워요'));
      await tester.pump();
      await tester.ensureVisible(find.text('다음'));
      await tester.tap(find.text('다음'));
      await tester.pumpAndSettle();

      final confirmAnswer = analytics.logged
          .where((e) => e.$2.name == 'survey_answered')
          .last;
      expect(confirmAnswer.$2.parameters, {
        'survey': 'v5_write',
        'entry': 'profile',
        'question': 'confirm',
        'choice': 'old',
        'reasons': ['too_much', 'check_hard'],
        'oldFirst': false,
        'v5Days': 0,
        'submissionId': 'sub-write-1',
      });

      // Close mid-survey from profile -> emits surveyClosed once, does NOT increment banner dismiss count.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      final closed = analytics.logged.where((e) => e.$2.name == 'survey_closed');
      expect(closed, hasLength(1));
      expect(closed.single.$2.parameters, {
        'survey': 'v5_write',
        'entry': 'profile',
        'question': 'overall',
        'submissionId': 'sub-write-1',
      });
      expect(surveyRepo.snapshot.writeDismissCount, 0);
    },
  );

  testWidgets('closing banner-entered survey early emits closed once and increments dismissCount', (
    tester,
  ) async {
    await pumpLauncher(
      tester,
      (ctx) => showV5FeedbackSurveySheet(
        ctx,
        survey: V5SurveyType.home,
        entry: V5SurveyEntry.banner,
        forceOldFirst: true,
        submissionIdOverride: 'sub-close-1',
      ),
    );

    await tester.tap(find.bySemanticsLabel('닫기'));
    await tester.pumpAndSettle();

    final closed = analytics.logged.where((e) => e.$2.name == 'survey_closed');
    expect(closed, hasLength(1));
    expect(closed.single.$2.parameters['question'], 'feed');
    expect(surveyRepo.snapshot.homeDismissCount, 1);
  });

  testWidgets(
    'banner shows only in All tab, logs view once across rebuilds, dismisses cleanly, and updates immediately on publish',
    (tester) async {
      final cubit = V5FeedCubit(_NoticeRepo())..load(V5List.feed);
      addTearDown(cubit.close);

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: BlocProvider.value(value: cubit, child: const Scaffold(body: V5FeedPage())),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially ineligible -> no banner.
      expect(find.byType(V5SurveyBanner), findsNothing);

      // Publish a new notice -> v5_write banner immediately appears in All tab!
      await surveyRepo.recordPublishedNotice();
      await tester.pumpAndSettle();

      expect(find.byType(V5SurveyBanner), findsOneWidget);
      expect(find.text('방금 쓴 작성 화면, 어땠나요?'), findsOneWidget);
      expect(find.text('🔥'), findsNothing);
      expect(
        analytics.logged.where((e) => e.$2.name == 'survey_banner'),
        hasLength(1),
      );

      // Trigger rebuild -> must NOT log duplicate view_survey_banner!
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: BlocProvider.value(value: cubit, child: const Scaffold(body: V5FeedPage())),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        analytics.logged.where((e) => e.$2.name == 'survey_banner'),
        hasLength(1),
      );

      // Switch to '모집' tab -> banner hidden!
      await tester.tap(find.text('모집'));
      await tester.pumpAndSettle();
      expect(find.byType(V5SurveyBanner), findsNothing);

      // Switch back to '전체' -> banner visible, MUST NOT emit duplicate view_survey_banner!
      await tester.tap(find.text('전체'));
      await tester.pumpAndSettle();
      expect(find.byType(V5SurveyBanner), findsOneWidget);
      expect(
        analytics.logged.where((e) => e.$2.name == 'survey_banner'),
        hasLength(1),
      );

      await tester.tap(find.bySemanticsLabel('닫기'));
      await tester.pumpAndSettle();
      expect(find.byType(V5SurveyBanner), findsNothing);
      final dismissEvents = analytics.logged.where(
        (e) => e.$2.name == 'survey_banner_dismiss',
      );
      expect(dismissEvents, hasLength(1));
      expect(dismissEvents.single.$2.parameters, {
        'survey': 'v5_write',
        'showCount': 1,
      });
    },
  );

  testWidgets(
    'survey banner does not log exposure while covered by another route and logs once after returning',
    (tester) async {
      final cubit = V5FeedCubit(_NoticeRepo())..load(V5List.feed);
      addTearDown(cubit.close);
      final navKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            navigatorKey: navKey,
            home: BlocProvider.value(
              value: cubit,
              child: const Scaffold(body: V5FeedPage()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Cover the feed with a pushed route BEFORE becoming eligible.
      navKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('COVER')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('COVER'), findsOneWidget);

      await surveyRepo.recordPublishedNotice();
      await tester.pumpAndSettle();

      // Covered route must suppress view_survey_banner exposure logging.
      expect(
        analytics.logged.where((e) => e.$2.name == 'survey_banner'),
        isEmpty,
      );

      // Pop covering route -> banner must not log while exit transition still covers it,
      // then logs once when the covering route has fully dismissed.
      navKey.currentState!.pop();
      await tester.pump();
      expect(
        analytics.logged.where((e) => e.$2.name == 'survey_banner'),
        isEmpty,
      );
      await tester.pumpAndSettle();
      expect(find.byType(V5SurveyBanner), findsOneWidget);
      expect(
        analytics.logged.where((e) => e.$2.name == 'survey_banner'),
        hasLength(1),
      );
    },
  );

  int exposures() =>
      analytics.logged.where((e) => e.$2.name == 'survey_banner').length;

  testWidgets('survey banner is not exposed while another tab is open', (
    tester,
  ) async {
    final cubit = V5FeedCubit(_NoticeRepo())..load(V5List.feed);
    addTearDown(cubit.close);
    final router = RootStackRouter.build(
      routes: [
        AutoRoute(
          path: '/',
          page: PageInfo('Tabs', builder: (_) => const AutoTabsRouter()),
          children: [
            AutoRoute(
              path: '',
              page: PageInfo(
                'Feed',
                builder: (_) => const Scaffold(body: V5FeedPage()),
              ),
            ),
            AutoRoute(
              path: 'other',
              page: PageInfo('Other', builder: (_) => const Text('OTHER')),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: BlocProvider.value(
          value: cubit,
          child: MaterialApp.router(routerConfig: router.config()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tabs = router.innerRouterOf<TabsRouter>('Tabs')!..setActiveIndex(1);
    await tester.pumpAndSettle();

    await surveyRepo.recordPublishedNotice();
    await tester.pumpAndSettle();
    expect(exposures(), 0);

    tabs.setActiveIndex(0);
    await tester.pumpAndSettle();
    expect(exposures(), 1);
  });

  testWidgets('survey banner is exposed only once scrolled into view', (
    tester,
  ) async {
    final cubit = V5FeedCubit(
      _NoticeRepo([
        for (var i = 1; i <= 20; i++)
          NoticeEntity.mock(
            id: i,
            createdAt: DateTime(2026, 12, 1),
            title: '공지 $i',
            content: '본문',
          ),
      ]),
    )..load(V5List.feed);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: BlocProvider.value(
            value: cubit,
            child: const Scaffold(body: V5FeedPage()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final list = find.byType(CustomScrollView);
    await tester.drag(list, const Offset(0, -150));
    await tester.pumpAndSettle();

    await surveyRepo.recordPublishedNotice();
    await tester.pumpAndSettle();
    expect(exposures(), 0);

    await tester.drag(list, const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(exposures(), 1);
  });

  testWidgets(
    'V5UiModeCard shows feedback rows only in v5, gates write row on publishedNoticeCount, and skips comparisons on re-answer',
    (tester) async {
      await tester.pumpWidget(
        TranslationProvider(
          child: const MaterialApp(home: Scaffold(body: V5UiModeCard())),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('새 UI 피드백 보내기'), findsOneWidget);
      expect(find.text('공지 작성 피드백 보내기'), findsNothing);

      // After publishing 1 notice, write feedback row appears reactively.
      await surveyRepo.recordPublishedNotice();
      await tester.pumpAndSettle();
      expect(find.text('공지 작성 피드백 보내기'), findsOneWidget);

      // Mark v5_home completed -> tapping row opens directly on overall step WITHOUT progress bar!
      await surveyRepo.recordSurveyCompleted(V5SurveyType.home);
      await tester.tap(find.text('새 UI 피드백 보내기'));
      await tester.pumpAndSettle();

      expect(find.text('앞으로 어떤 UI를\n계속 쓰고 싶으세요?'), findsOneWidget);
      expect(find.text('4 / 4'), findsNothing);
      expect(find.text('1 / 4'), findsNothing);

      // Close sheet and switch useV5=false -> feedback rows hidden.
      await tester.tap(find.bySemanticsLabel('닫기'));
      await tester.pumpAndSettle();
      settings.useV5 = false;
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: V5UiModeCard(key: const ValueKey('legacy-ui-mode')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('새 UI 피드백 보내기'), findsNothing);
      expect(find.text('공지 작성 피드백 보내기'), findsNothing);
    },
  );

  testWidgets('V5RevertSurveySheet requires >=1 chip and emits reason/submitted + completed', (
    tester,
  ) async {
    await pumpLauncher(
      tester,
      (ctx) => showV5RevertSurveySheet(ctx, submissionIdOverride: 'sub-rev-1'),
    );

    expect(find.text('새 UI를 껐어요'), findsOneWidget);
    expect(find.text('어떤 점 때문에 돌아오셨나요?'), findsOneWidget);
    expect(surveyRepo.snapshot.revertShown, isTrue);

    V5Button submitBtn() =>
        tester.widget<V5Button>(find.widgetWithText(V5Button, '보내기'));
    expect(submitBtn().onPressed, isNull);

    await tester.tap(find.text('공지가 눈에 잘 안 들어와요'));
    await tester.tap(find.text('오류가 있어요'));
    await tester.pump();
    expect(submitBtn().onPressed, isNotNull);

    await tester.tap(find.text('보내기'));
    await tester.pumpAndSettle();
    expect(find.text('답변을 잘 받았어요'), findsOneWidget);

    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();

    expect(analytics.logged.map((e) => '${e.$1.name}_${e.$2.name}').toList(), [
      'action_survey_started',
      'action_survey_answered',
      'action_survey_completed',
    ]);
    expect(analytics.logged[1].$2.parameters, {
      'survey': 'v5_revert',
      'entry': 'revert',
      'question': 'reason',
      'choice': 'submitted',
      'reasons': ['hard_to_read', 'bug'],
      'v5Days': 0,
      'submissionId': 'sub-rev-1',
    });
  });

  testWidgets(
    '320x568 viewport with 1.5x text scale has zero overflow across comparison, overall with keyboard, and revert sheets',
    (tester) async {
      await pumpLauncher(
        tester,
        (ctx) => showV5FeedbackSurveySheet(
          ctx,
          survey: V5SurveyType.home,
          entry: V5SurveyEntry.profile,
          forceOldFirst: true,
        ),
        surface: const Size(320, 568),
        textScale: 1.5,
      );
      expect(tester.takeException(), isNull);

      // Expand old reasons at 320x568 @ 1.5x.
      await tester.ensureVisible(find.text('이전 UI'));
      await tester.tap(find.text('이전 UI'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Advance to overall step with simulated keyboard open.
      await tester.ensureVisible(find.text('다음'));
      await tester.tap(find.text('다음'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('새 UI'));
      await tester.tap(find.text('새 UI'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('새 UI'));
      await tester.tap(find.text('새 UI'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Close and verify revert sheet at 320x568 @ 1.5x.
      await tester.ensureVisible(find.bySemanticsLabel('닫기'));
      await tester.tap(find.bySemanticsLabel('닫기'));
      await tester.pumpAndSettle();

      await pumpLauncher(
        tester,
        (ctx) => showV5RevertSurveySheet(ctx),
        surface: const Size(320, 568),
        textScale: 1.5,
        viewInsetsBottom: 180,
      );
      expect(tester.takeException(), isNull);
    },
  );

  test('all four locales define v5.survey strings', () async {
    for (final locale in AppLocale.values) {
      final s = (await locale.build()).v5.survey;
      expect(s.oldUi, isNotEmpty);
      expect(s.newUi, isNotEmpty);
      expect(s.banner.homeTitle, isNotEmpty);
      expect(s.banner.writeTitle, isNotEmpty);
      expect(s.home.feedTitle, isNotEmpty);
      expect(s.write.confirmTitle, isNotEmpty);
      expect(s.write.confirmReasons.tooMuch, isNotEmpty);
      expect(s.write.confirmReasons.checkHard, isNotEmpty);
    expect(s.revert.badge, isNotEmpty);
    expect(s.revert.reasons.justComparing, isNotEmpty);
  }
  });

  testWidgets(
    'failed recordSurveyCompleted keeps answers, shows error toast, and retries save without duplicate analytics',
    (tester) async {
      addTearDown(V5Toast.dismiss);
      final flakyRepo = _FlakySurveyRepo()..failCompleteOnce = true;
      sl.unregister<V5SurveyRepository>();
      sl.registerSingleton<V5SurveyRepository>(flakyRepo);

      await pumpLauncher(
        tester,
        (ctx) => showV5FeedbackSurveySheet(
          ctx,
          survey: V5SurveyType.home,
          entry: V5SurveyEntry.profile,
          forceOldFirst: true,
          submissionIdOverride: 'sub-retry-1',
        ),
      );

      for (var i = 0; i < 3; i++) {
        await tester.tap(find.text('새 UI'));
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('새 UI를 계속 쓸래요'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '저장 실패 재시도 메모');
      await tester.pumpAndSettle();

      // First submit fails persistence -> stays on overall step, shows error toast,
      // and locks submitted inputs so retry remains consistent with sent analytics.
      await tester.tap(find.text('보내기'));
      await tester.pumpAndSettle();
      expect(find.text('답변을 잘 받았어요'), findsNothing);
      expect(find.widgetWithText(V5Toast, t.v5.saveFailed), findsOneWidget);
      expect(find.text('저장 실패 재시도 메모'), findsOneWidget);
      expect(flakyRepo.completeAttempts, 1);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);

      // Tapping another overall option while locked does not change the answer.
      await tester.tap(find.text(t.v5.survey.home.backToOld));
      await tester.pump();

      // Second submit succeeds -> confirms completion without duplicating analytics.
      await tester.tap(find.text('보내기'));
      await tester.pumpAndSettle();
      expect(find.text('답변을 잘 받았어요'), findsOneWidget);
      expect(flakyRepo.completeAttempts, 2);
      // 3 comparison answers + 1 overall answer = 4 total (no duplicate on retry).
      expect(
        analytics.logged.where((e) => e.$2.name == 'survey_answered'),
        hasLength(4),
      );
      expect(
        analytics.logged.where((e) => e.$2.name == 'survey_completed'),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'revert survey save failure keeps selections, shows toast, and retries without duplicate analytics',
    (tester) async {
      addTearDown(V5Toast.dismiss);
      final flakyRepo = _FlakySurveyRepo()..failCompleteOnce = true;
      sl.unregister<V5SurveyRepository>();
      sl.registerSingleton<V5SurveyRepository>(flakyRepo);

      await pumpLauncher(
        tester,
        (ctx) => showV5RevertSurveySheet(ctx, submissionIdOverride: 'sub-rev-1'),
      );

      await tester.tap(find.text(t.v5.survey.revert.reasons.slow));
      await tester.pumpAndSettle();

      await tester.tap(find.text(t.v5.survey.submit));
      await tester.pumpAndSettle();
      expect(find.text(t.v5.survey.doneTitle), findsNothing);
      expect(find.widgetWithText(V5Toast, t.v5.saveFailed), findsOneWidget);
      expect(flakyRepo.completeAttempts, 1);

      // Tapping the selected reason while locked must not deselect it or disable retry.
      await tester.tap(find.text(t.v5.survey.revert.reasons.slow));
      await tester.pump();

      await tester.tap(find.text(t.v5.survey.submit));
      await tester.pumpAndSettle();
      expect(find.text(t.v5.survey.doneTitle), findsOneWidget);
      expect(flakyRepo.completeAttempts, 2);
      expect(
        analytics.logged.where((e) => e.$2.name == 'survey_answered'),
        hasLength(1),
      );
      expect(
        analytics.logged.where((e) => e.$2.name == 'survey_completed'),
        hasLength(1),
      );
    },
  );
}

class _FlakySurveyRepo extends V5SurveyRepository {
  _FlakySurveyRepo() : super.inMemory();

  bool failCompleteOnce = false;
  int completeAttempts = 0;

  @override
  Future<void> recordSurveyCompleted(V5SurveyType survey) async {
    completeAttempts++;
    if (failCompleteOnce) {
      failCompleteOnce = false;
      throw StateError('hive write failed');
    }
    return super.recordSurveyCompleted(survey);
  }
}
