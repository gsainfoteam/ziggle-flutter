import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_auth_2_platform_interface/flutter_web_auth_2_platform_interface.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/auth/domain/repositories/auth_repository.dart';
import 'package:ziggle/app/modules/auth/presentation/pages/withdraw_page.dart';
import 'package:ziggle/app/modules/auth/presentation/v5/v5_withdraw_page.dart';
import 'package:ziggle/app/modules/common/domain/v5_survey_config.dart';
import 'package:ziggle/app/modules/common/presentation/v5/ui_mode.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_dialog.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_navigation_bar.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_survey_banner.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_toast.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_navigation_bar.dart';
import 'package:ziggle/app/modules/core/data/repositories/mock_analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/enums/api_channel.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/repositories/api_channel_repository.dart';
import 'package:ziggle/app/modules/notices/data/models/author_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_model.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_list_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_reaction_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_category.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_list_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/pages/list_page.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_page.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_notice_card.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_written_notices_page.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/banner_carousel.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/list_layout.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';
import 'package:ziggle/app/modules/user/data/repositories/v5_survey_repository.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/modules/user/domain/repositories/developer_option_repository.dart';
import 'package:ziggle/app/modules/user/domain/repositories/notification_setting_repository.dart';
import 'package:ziggle/app/modules/user/domain/repositories/user_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/auth_bloc.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/developer_option_bloc.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/app/modules/user/presentation/pages/license_page.dart';
import 'package:ziggle/app/modules/user/presentation/pages/packages_page.dart';
import 'package:ziggle/app/modules/user/presentation/pages/profile_page.dart';
import 'package:ziggle/app/modules/user/presentation/v5/v5_menu.dart';
import 'package:ziggle/app/modules/user/presentation/v5/v5_package_licenses_page.dart';
import 'package:ziggle/app/modules/user/presentation/v5/v5_packages_page.dart';
import 'package:ziggle/app/modules/user/presentation/v5/v5_profile_page.dart';
import 'package:ziggle/app/modules/user/presentation/v5/v5_setting_page.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/strings.g.dart';

class _UserRepository implements UserRepository {
  bool failWithdraw = false;
  int withdrawCalls = 0;
  Future<void>? pendingWithdraw;

  @override
  Stream<UserEntity?> get me => const Stream.empty();
  @override
  Future<UserEntity?> refetchMe() async => null;
  @override
  Future<void> consent() async {}
  @override
  Future<void> withdraw() async {
    withdrawCalls++;
    await pendingWithdraw;
    if (failWithdraw) throw StateError('network error');
  }
}

class _UserBloc extends UserBloc {
  _UserBloc(this.repo) : super(repo, MockAnalyticsRepository());
  final _UserRepository repo;
  void changeUser(UserEntity? user) => emit(UserState.done(user));
}

class _AuthRepository implements AuthRepository {
  int logouts = 0;
  @override
  Stream<bool> get isSignedIn => const Stream.empty();
  @override
  Future<void> login() async {}
  @override
  Future<void> logout() async => logouts++;
}

class _DeveloperOptionRepository implements DeveloperOptionRepository {
  @override
  Future<bool> getDeveloperOption() async => false;
  @override
  Future<void> setDeveloperOption(bool value) async {}
}

class _ApiChannelRepository implements ApiChannelRepository {
  @override
  Stream<ApiChannel> get channel => const Stream.empty();
  @override
  void setChannel(ApiChannel channel) {}
  @override
  ApiChannel toggleChannel() => ApiChannel.byMode();
  @override
  String get ziggleBaseUrl => '';
}

class _NotificationSettingRepository implements NotificationSettingRepository {
  bool enabled = false;
  @override
  Future<bool> isNotificationEnabled() async => enabled;
  @override
  Future<bool> enableNotification() async => enabled = true;
}

class _SettingRepository extends Fake implements HiveSettingRepository {
  @override
  bool useV5 = true;
  @override
  bool v5PromptShown = true;
  Future<void>? pendingSetUseV5;
  @override
  Future<void> setUseV5(bool enabled) async {
    await pendingSetUseV5;
    useV5 = enabled;
    if (enabled) v5PromptShown = true;
  }

  @override
  Future<void> setV5PromptShown(bool shown) async => v5PromptShown = shown;
}

class _WebAuth extends Fake
    with MockPlatformInterfaceMixin
    implements FlutterWebAuth2Platform {
  final urls = <String>[];

  @override
  Future<String> authenticate({
    required String url,
    required String callbackUrlScheme,
    required Map<String, dynamic> options,
  }) async {
    urls.add(url);
    throw PlatformException(code: 'CANCELED');
  }

  @override
  Future clearAllDanglingCalls() async {}
}

PageInfo _placeholder(String name) =>
    PageInfo(name, builder: (_) => Scaffold(body: Text(name)));

class _Notices extends Fake implements NoticeRepository {
  _Notices({List<NoticeEntity> items = const [], this.pageSize})
    : items = [...items];

  List<NoticeEntity> items;
  final int? pageSize;
  final requestedTypes = <NoticeType>[];
  final requestedOffsets = <int>[];

  @override
  Future<NoticeListEntity> getNotices({
    int? offset,
    int? limit,
    String? search,
    List<String> tags = const [],
    NoticeType type = NoticeType.all,
    String? groupId,
    String? authorId,
  }) async {
    final start = offset ?? 0;
    requestedTypes.add(type);
    requestedOffsets.add(start);
    if (pageSize != null) {
      return NoticeListEntity(
        total: items.length,
        list: items.skip(start).take(pageSize!).toList(),
      );
    }
    return NoticeListEntity(
      total: items.length,
      list: start == 0 ? items : const [],
    );
  }

  @override
  Future<void> setBookmark(int id, bool bookmarked) async {}

  @override
  Future<NoticeEntity> addReaction(int id, String emoji) async =>
      items.firstWhere((n) => n.id == id).addReaction(NoticeReaction.like);

  @override
  Future<NoticeEntity> removeReaction(int id, String emoji) async =>
      items.firstWhere((n) => n.id == id).removeReaction(NoticeReaction.like);
}

class _ShellRouter extends RootStackRouter {
  @override
  List<AutoRoute> get routes => [
    AutoRoute(
      page: ZiggleBottomNavigationRoute.page,
      initial: true,
      children: [
        AutoRoute(page: FeedRoute.page, initial: true),
        AutoRoute(page: CategoryRoute.page),
        AutoRoute(page: V5BookmarksRoute.page),
        AutoRoute(page: ProfileRoute.page),
      ],
    ),
    AutoRoute(page: SettingRoute.page),
    AutoRoute(page: _placeholder(NoticeWriteBodyRoute.name)),
  ];
}

class _Router extends RootStackRouter {
  _Router(this.initial);

  final Widget initial;

  @override
  List<AutoRoute> get routes => [
    AutoRoute(page: PageInfo('V5Page', builder: (_) => initial), initial: true),
    AutoRoute(page: SettingRoute.page),
    AutoRoute(page: V5WrittenNoticesRoute.page),
    AutoRoute(page: V5WithdrawRoute.page),
    AutoRoute(page: V5PackagesRoute.page),
    AutoRoute(page: V5PackageLicensesRoute.page),
    for (final name in [
      FeedRoute.name,
      ListRoute.name,
      WithdrawRoute.name,
      SingleNoticeShellRoute.name,
    ])
      AutoRoute(page: _placeholder(name)),
  ];
}

void main() {
  late _UserBloc userBloc;
  late _AuthRepository authRepository;
  late AuthBloc authBloc;
  late DeveloperOptionBloc developerOptionBloc;
  late _NotificationSettingRepository notifications;
  late _SettingRepository settings;
  late _WebAuth webAuth;

  setUp(() async {
    await LocaleSettings.setLocale(AppLocale.ko);
    PackageInfo.setMockInitialValues(
      appName: 'Ziggle',
      packageName: 'me.gistory.ziggle',
      version: '4.5.3',
      buildNumber: '1',
      buildSignature: '',
    );
    dotenv.loadFromString(envString: 'IDP_REDIRECT_SCHEME=ziggle');
    webAuth = _WebAuth();
    FlutterWebAuth2Platform.instance = webAuth;
    notifications = _NotificationSettingRepository();
    settings = _SettingRepository();
    sl
      ..registerSingleton<AnalyticsRepository>(MockAnalyticsRepository())
      ..registerSingleton<NotificationSettingRepository>(notifications)
      ..registerSingleton<HiveSettingRepository>(settings);
    // Created and closed outside the widget test's fake-async zone: inside
    // it, Bloc.close never completes and the test hangs.
    userBloc = _UserBloc(_UserRepository())
      ..changeUser(
        UserEntity(
          uuid: 'preview-user',
          name: '이정우',
          email: 'preview@example.invalid',
          studentId: '20260000',
          consent: DateTime(2026),
        ),
      );
    authRepository = _AuthRepository();
    authBloc = AuthBloc(authRepository, MockAnalyticsRepository());
    developerOptionBloc = DeveloperOptionBloc(
      _DeveloperOptionRepository(),
      _ApiChannelRepository(),
    );
  });
  tearDown(() async {
    await userBloc.close();
    await authBloc.close();
    await developerOptionBloc.close();
    await sl.reset();
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  Future<void> pump(
    WidgetTester tester,
    Widget page, {
    RootStackRouter? shell,
    bool settle = true,
  }) async {
    tester.view
      ..physicalSize = const Size(393, 852) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final router = shell ?? _Router(page);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: MultiBlocProvider(
          providers: [
            BlocProvider<UserBloc>.value(value: userBloc),
            BlocProvider<AuthBloc>.value(value: authBloc),
            BlocProvider<DeveloperOptionBloc>.value(value: developerOptionBloc),
          ],
          child: MaterialApp.router(
            routerConfig: router.config(
              navigatorObservers: () => [AutoRouteObserver()],
            ),
          ),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      // The login button keeps a loading animation alive.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  }

  testWidgets(
    'switching modes resets the shell and action tabs preserve the profile',
    (tester) async {
      final router = _ShellRouter();
      sl.registerSingleton<NoticeRepository>(_Notices());
      sl.registerFactory<NoticeListBloc>(() => NoticeListBloc(sl()));
      await pump(tester, const SizedBox.shrink(), shell: router);
      expect(find.byType(V5FeedPage), findsOneWidget);
      await tester.tap(find.text('내 정보'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('작성'));
      await tester.pumpAndSettle();
      expect(find.text(NoticeWriteBodyRoute.name), findsOneWidget);
      await router.maybePop();
      await tester.pumpAndSettle();
      expect(find.byType(V5ProfilePage), findsOneWidget);
      expect(find.text('새 UI 사용'), findsOneWidget);
      await tester.tap(find.byType(V5Toggle));
      await tester.pumpAndSettle();
      expect(find.byType(ZiggleNavigationBar), findsOneWidget);
      expect(router.stack.length, 1);
      expect(router.topRoute.name, FeedRoute.name);
      await tester.tap(find.bySemanticsLabel('내 정보'));
      await tester.pumpAndSettle();
      expect(find.text('새 UI 사용'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('새 UI 사용')).dy,
        lessThan(tester.getTopLeft(find.text('설정')).dy),
      );
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.byType(V5NavigationBar), findsOneWidget);
      expect(find.byType(V5FeedPage), findsOneWidget);
      expect(router.stack.length, 1);
      expect(router.topRoute.name, FeedRoute.name);
    },
  );

  for (final v5 in [false, true]) {
    testWidgets('signed-out profile offers the UI switch (v5: $v5)', (
      tester,
    ) async {
      userBloc.changeUser(null);
      settings.useV5 = v5;
      await pump(tester, const ProfilePage(), settle: false);
      expect(find.text(t.user.login.title), findsOneWidget);
      expect(find.text('새 UI 사용'), findsOneWidget);
      expect(find.byType(v5 ? V5Toggle : Switch), findsOneWidget);
      await tester.tap(find.text('새 UI 사용'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(settings.useV5, !v5);
      expect(find.text(FeedRoute.name), findsOneWidget);
    });
  }

  testWidgets('profile shows the user and opens the v5 settings', (
    tester,
  ) async {
    await pump(tester, const V5ProfilePage());

    expect(find.text('이정우'), findsOneWidget);
    expect(find.text('20260000'), findsOneWidget);
    expect(find.text('preview@example.invalid'), findsOneWidget);
    expect(find.text('회원 정보 수정 · 아이디 및 비밀번호 변경'), findsOneWidget);

    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    expect(find.byType(V5SettingPage), findsOneWidget);
    expect(find.text('새 UI 사용'), findsNothing);
    expect(find.text('화면'), findsNothing);
  });

  testWidgets('profile rows keep the existing account actions', (tester) async {
    await pump(tester, const V5ProfilePage());

    await tester.tap(find.text('계정'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(webAuth.urls, ['https://account.gistory.me/']);

    await tester.tap(find.text('로그아웃'));
    await tester.pumpAndSettle();
    expect(find.byType(V5Dialog), findsOneWidget);
    expect(find.text('로그아웃할까요?'), findsOneWidget);
    final confirmButton = tester.widget<V5Button>(
      find.ancestor(
        of: find.descendant(
          of: find.byType(V5Dialog),
          matching: find.text('로그아웃'),
        ),
        matching: find.byType(V5Button),
      ),
    );
    expect(confirmButton.style, V5ButtonStyle.primary);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(authRepository.logouts, 0);

    await tester.tap(find.text('로그아웃'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(V5Dialog), matching: find.text('로그아웃')),
    );
    await tester.pumpAndSettle();
    expect(authRepository.logouts, 1);

    await tester.tap(find.text('회원 탈퇴'));
    await tester.pumpAndSettle();
    expect(find.byType(V5WithdrawPage), findsOneWidget);
    expect(find.byType(WithdrawPage), findsNothing);
  });

  for (final v5 in [true, false]) {
    testWidgets('withdraw confirmation uses v5 dialog only in v5 mode ($v5)', (
      tester,
    ) async {
      settings.useV5 = v5;
      await pump(tester, const WithdrawPage(), settle: false);
      await tester.tap(find.text('탈퇴하기'), warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(V5Dialog), v5 ? findsOneWidget : findsNothing);
      expect(
        find.byType(CupertinoAlertDialog),
        v5 ? findsNothing : findsOneWidget,
      );
      if (v5) {
        final dangerButton = tester.widget<V5Button>(
          find.ancestor(
            of: find.descendant(
              of: find.byType(V5Dialog),
              matching: find.text('탈퇴하기'),
            ),
            matching: find.byType(V5Button),
          ),
        );
        expect(dangerButton.style, V5ButtonStyle.danger);
      }
      await tester.tap(
        find.descendant(
          of: v5 ? find.byType(V5Dialog) : find.byType(CupertinoAlertDialog),
          matching: find.text('취소'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(V5Dialog), findsNothing);
      expect(find.byType(CupertinoAlertDialog), findsNothing);
    });
  }

  testWidgets('settings turns notifications on and shows the version', (
    tester,
  ) async {
    await pump(tester, const V5SettingPage());

    expect(find.text('알림이 꺼져 있어요'), findsOneWidget);
    expect(find.text('v4.5.3'), findsOneWidget);

    await tester.tap(find.text('알림이 꺼져 있어요'));
    await tester.pumpAndSettle();
    expect(find.text('알림이 켜져 있어요'), findsOneWidget);
  });

  testWidgets('turning the new UI off saves it and returns to the feed', (
    tester,
  ) async {
    await pump(tester, const V5ProfilePage());

    await tester.tap(find.text('새 UI 사용'));
    await tester.pumpAndSettle();

    expect(settings.useV5, isFalse);
    expect(find.text(FeedRoute.name), findsOneWidget);
  });

  testWidgets('ten taps on the team name enable developer mode', (
    tester,
  ) async {
    await pump(tester, const V5SettingPage());
    expect(find.text('개발자 모드'), findsNothing);

    // The label turns into a countdown that keeps the same right edge.
    final team =
        tester.getBottomRight(find.text('학생회 정보국 인포팀')) - const Offset(2, 2);
    for (var i = 0; i < 10; i++) {
      await tester.tapAt(team);
      await tester.pump();
    }
    // The bloc lives outside the fake-async zone, so let it handle the event.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    expect(find.text('개발자 모드'), findsOneWidget);
  });

  testWidgets(
    'non-release developer actions prepare home survey banner and reset survey state',
    (tester) async {
      addTearDown(V5Toast.dismiss);
      final now = DateTime(2026, 12, 25, 18, 0);
      final surveyRepo = V5SurveyRepository.inMemory(now: () => now);
      sl.registerSingleton<V5SurveyRepository>(surveyRepo);

      await surveyRepo.recordV5Session(useV5: true);
      await surveyRepo.recordPublishedNotice();
      await surveyRepo.recordBannerDismissed(V5SurveyType.home);
      await surveyRepo.recordBannerDismissed(V5SurveyType.home);
      await surveyRepo.recordSurveyCompleted(V5SurveyType.home);
      await surveyRepo.markRevertShown();
      expect(surveyRepo.activeBanner(useV5: true), isNull);

      await pump(tester, const V5ProfilePage(), settle: false);
      await tester.pump(const Duration(milliseconds: 100));

      final listFinder = find.byType(ListView);
      await tester.drag(listFinder, const Offset(0, -600));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('개발용'), findsOneWidget);
      expect(find.text('홈 설문 배너 바로 보기'), findsOneWidget);
      expect(find.text('설문 기록 초기화'), findsOneWidget);

      await tester.ensureVisible(find.text('홈 설문 배너 바로 보기'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('홈 설문 배너 바로 보기'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(surveyRepo.activeBanner(useV5: true), V5SurveyType.home);
      expect(find.text('홈의 전체 탭에서 배너를 확인하세요'), findsOneWidget);

      await tester.ensureVisible(find.text('설문 기록 초기화'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('설문 기록 초기화'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(surveyRepo.activeBanner(useV5: true), isNull);
      expect(surveyRepo.snapshot.revertShown, isFalse);
      expect(find.text('설문 기록을 초기화했어요'), findsOneWidget);

      // Drain toast display + exit animation timer cleanly.
      await tester.pump(const Duration(seconds: 3));
    },
  );

  testWidgets(
    'My Notices from v5 profile opens V5WrittenNoticesPage without banners and syncs detail changes',
    (tester) async {
      final notice = NoticeEntity.mock(
        title: '내가 작성한 테스트 공지',
        content: '본문 내용입니다',
        createdAt: DateTime(2026, 12, 25, 10, 0),
        reactions: [
          NoticeReactionEntity(
            emoji: '🔥',
            count: 3,
            isReacted: false,
          ),
        ],
      );
      final notices = _Notices(items: [notice]);
      sl.registerSingleton<NoticeRepository>(notices);

      await pump(tester, const V5ProfilePage());

      await tester.tap(find.text('내가 쓴 공지'));
      await tester.pumpAndSettle();

      expect(find.byType(V5WrittenNoticesPage), findsOneWidget);
      expect(find.byType(ListPage), findsNothing);
      expect(find.byType(ListLayout), findsNothing);
      expect(find.byType(BannerCarousel), findsNothing);
      expect(find.byType(V5SurveyBanner), findsNothing);
      // No category chips in written notices list.
      expect(find.text('전체'), findsNothing);
      expect(find.text('모집'), findsNothing);

      expect(notices.requestedTypes, [NoticeType.written]);
      expect(find.text('내가 쓴 공지'), findsOneWidget);
      expect(find.byType(V5NoticeCard), findsOneWidget);
      expect(find.text('내가 작성한 테스트 공지'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);

      // Sync from detail (NoticeBloc broadcasts via V5FeedCubit static streams).
      V5FeedCubit.notifyReactions(notice.id, [
        NoticeReactionEntity(emoji: '🔥', count: 4, isReacted: true),
      ]);
      V5FeedCubit.notifyBookmark(notice.id, true);
      await tester.pump();
      await tester.pump();

      expect(find.text('4'), findsOneWidget);
      final card = tester.widget<V5NoticeCard>(find.byType(V5NoticeCard));
      expect(card.notice.isBookmarked, isTrue);

      // Tapping the card opens notice detail route.
      await tester.tap(find.text('내가 작성한 테스트 공지'));
      await tester.pumpAndSettle();
      expect(find.text(SingleNoticeShellRoute.name), findsOneWidget);

      // Simulate deleting the notice on detail via NoticeBloc broadcast and
      // popping back -> written list removes it in-place without refetching page 0.
      V5FeedCubit.notifyDeleted(notice.id);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(find.byType(V5WrittenNoticesPage), findsOneWidget);
      expect(find.text('내가 작성한 테스트 공지'), findsNothing);
      expect(find.text('아직 쓴 공지가 없어요'), findsOneWidget);
      expect(notices.requestedTypes, [NoticeType.written]);
    },
  );

  testWidgets(
    'V5WrittenNoticesPage preserves loaded pagination on return from detail while applying updates in-place',
    (tester) async {
      final items = <NoticeModel>[
        for (var i = 1; i <= 4; i++)
          NoticeModel(
            id: i,
            views: 0,
            title: '작성 공지 $i',
            content: '본문 $i',
            createdAt: DateTime(2026, 12, 25, 10 - i),
            publishedAt: DateTime(2026, 12, 25, 10 - i),
            reactions: const [],
            author: const AuthorModel(name: '이정우', uuid: 'preview-user'),
            category: NoticeCategory.etc,
          ),
      ];
      final notices = _Notices(items: items, pageSize: 2);
      sl.registerSingleton<NoticeRepository>(notices);

      await pump(tester, const V5ProfilePage());
      await tester.tap(find.text('내가 쓴 공지'));
      await tester.pumpAndSettle();

      // Short list auto-loads page 2 so both pages (4 notices) are loaded.
      expect(notices.requestedOffsets, [0, 2]);
      expect(find.byType(V5NoticeCard), findsNWidgets(4));

      // Navigate into detail and return without destructive page-0 reload.
      await tester.tap(find.text('작성 공지 1'));
      await tester.pumpAndSettle();
      expect(find.text(SingleNoticeShellRoute.name), findsOneWidget);

      V5FeedCubit.notifyUpdated(items[0].copyWith(title: '수정된 작성 공지 1'));
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();

      expect(notices.requestedOffsets, [0, 2]);
      expect(find.byType(V5NoticeCard), findsNWidgets(4));
      expect(find.text('수정된 작성 공지 1'), findsOneWidget);
      expect(find.text('작성 공지 4'), findsOneWidget);
    },
  );

  testWidgets(
    'V5WrittenNoticesPage shows empty state with localized copy and no banners',
    (tester) async {
      final notices = _Notices(items: const []);
      sl.registerSingleton<NoticeRepository>(notices);

      await pump(tester, const V5ProfilePage());

      await tester.tap(find.text('내가 쓴 공지'));
      await tester.pumpAndSettle();

      expect(find.byType(V5WrittenNoticesPage), findsOneWidget);
      expect(find.byType(BannerCarousel), findsNothing);
      expect(find.byType(V5SurveyBanner), findsNothing);
      expect(find.text('아직 쓴 공지가 없어요'), findsOneWidget);
      expect(find.text('작성 탭에서 첫 공지를 올려 보세요'), findsOneWidget);
      expect(notices.requestedTypes, [NoticeType.written]);

      // Back button returns to profile.
      await tester.tap(find.text('내 정보'));
      await tester.pumpAndSettle();
      expect(find.byType(V5ProfilePage), findsOneWidget);
    },
  );

  test('all four locales define written notices empty state strings', () async {
    for (final locale in AppLocale.values) {
      final v5 = (await locale.build()).v5;
      expect(v5.noWrittenNotices, isNotEmpty);
      expect(v5.writtenNoticesHint, isNotEmpty);
    }
  });

  test('an overlapping withdrawal completes without a second API call', () async {
    final request = Completer<void>();
    final first = Completer<void>();
    final duplicate = Completer<void>();
    final duplicateOutcome = duplicate.future.then<Object?>(
      (_) => null,
      onError: (Object error) => error,
    );
    userBloc.repo.pendingWithdraw = request.future;
    userBloc.add(UserEvent.withdraw(result: first));
    try {
      await Future<void>.delayed(Duration.zero);
      expect(userBloc.repo.withdrawCalls, 1);
      userBloc.add(UserEvent.withdraw(result: duplicate));
      await Future<void>.delayed(Duration.zero);

      expect(duplicate.isCompleted, isTrue);
      expect(await duplicateOutcome, isA<StateError>());
      expect(userBloc.repo.withdrawCalls, 1);
      expect(first.isCompleted, isFalse);
    } finally {
      request.complete();
      await first.future;
    }
    expect(userBloc.state.user, isNull);
  });

  testWidgets('V5WithdrawPage opens from v5 profile, confirms via V5Dialog, and logs out to feed', (
    tester,
  ) async {
    await pump(tester, const V5ProfilePage());

    await tester.tap(find.text('회원 탈퇴'));
    await tester.pumpAndSettle();
    expect(find.byType(V5WithdrawPage), findsOneWidget);
    expect(find.byType(WithdrawPage), findsNothing);
    expect(find.text(t.user.withdraw.description), findsOneWidget);

    // Cancel returns to profile.
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(find.byType(V5ProfilePage), findsOneWidget);

    // Confirm withdrawal via V5Dialog -> withdraw + logout + replaceAll FeedRoute.
    await tester.tap(find.text('회원 탈퇴'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('탈퇴하기'));
    await tester.pumpAndSettle();
    expect(find.byType(V5Dialog), findsOneWidget);
    expect(find.text(t.user.withdraw.confirm), findsOneWidget);

    await tester.tap(
      find.descendant(of: find.byType(V5Dialog), matching: find.text('탈퇴하기')),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(authRepository.logouts, 1);
    expect(find.text(FeedRoute.name), findsOneWidget);
  });

  testWidgets('V5WithdrawPage resets loading on failure and permits retry', (
    tester,
  ) async {
    addTearDown(V5Toast.dismiss);
    userBloc.repo.failWithdraw = true;
    await pump(tester, const V5WithdrawPage());

    await tester.tap(find.text('탈퇴하기'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(V5Dialog), matching: find.text('탈퇴하기')),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(userBloc.repo.withdrawCalls, 1);
    expect(authRepository.logouts, 0);
    expect(find.byType(V5WithdrawPage), findsOneWidget);
    expect(find.text(t.v5.saveFailed), findsOneWidget);

    // Retry now succeeds cleanly.
    userBloc.repo.failWithdraw = false;
    await tester.tap(find.text('탈퇴하기'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(V5Dialog), matching: find.text('탈퇴하기')),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();

    expect(userBloc.repo.withdrawCalls, 2);
    expect(authRepository.logouts, 1);
    expect(find.text(FeedRoute.name), findsOneWidget);

    // Drain toast timer cleanly.
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('V5SettingPage opens V5PackagesPage and V5PackageLicensesPage instead of legacy pages', (
    tester,
  ) async {
    LicenseRegistry.addLicense(
      () => Stream.value(
        const LicenseEntryWithLineBreaks(
          ['ziggle_v5_test_pkg'],
          'MIT License\n\nPermission is hereby granted.',
        ),
      ),
    );

    await pump(tester, const V5SettingPage());

    await tester.tap(find.text('오픈소스 라이선스'));
    await tester.pumpAndSettle();
    expect(find.byType(V5PackagesPage), findsOneWidget);
    expect(find.byType(PackagesPage), findsNothing);

    await tester.scrollUntilVisible(
      find.text('ziggle_v5_test_pkg'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('ziggle_v5_test_pkg'));
    await tester.pumpAndSettle();

    expect(find.byType(V5PackageLicensesPage), findsOneWidget);
    expect(find.byType(PackageLicensesPage), findsNothing);
    expect(find.text('ziggle_v5_test_pkg'), findsOneWidget);
    expect(find.textContaining('MIT License'), findsOneWidget);
    expect(find.textContaining('Permission is hereby granted.'), findsOneWidget);
  });

  testWidgets(
    'V5PackagesPage distinguishes load errors (with retry) from an empty license list',
    (tester) async {
      var shouldFail = true;
      var attempts = 0;
      await pump(
        tester,
        V5PackagesPage.forTesting(
          loadLicenses: () async {
            attempts++;
            if (shouldFail) throw StateError('failed to read licenses');
            return const [];
          },
        ),
      );

      expect(attempts, 1);
      expect(find.text(t.v5.licensesLoadFailed), findsOneWidget);
      expect(find.text(t.v5.licensesEmpty), findsNothing);
      final retry = find.widgetWithText(TextButton, t.v5.retry);
      expect(retry, findsOneWidget);

      shouldFail = false;
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(attempts, 2);
      expect(find.text(t.v5.licensesLoadFailed), findsNothing);
      expect(find.text(t.v5.licensesEmpty), findsOneWidget);
    },
  );

  testWidgets(
    'chatbot unavailable toast from tab shell is positioned above V5NavigationBar',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      V5NavigationBar.debugIsNative = false;
      addTearDown(() => V5NavigationBar.debugIsNative = null);
      addTearDown(V5Toast.dismiss);
      sl.registerSingleton<NoticeRepository>(_Notices());

      final shellRouter = _ShellRouter();
      addTearDown(shellRouter.dispose);
      await tester.pumpWidget(
        TranslationProvider(
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(393, 852),
              viewPadding: EdgeInsets.only(bottom: 34),
            ),
            child: MultiBlocProvider(
              providers: [
                BlocProvider<UserBloc>.value(value: userBloc),
                BlocProvider<AuthBloc>.value(value: authBloc),
              ],
              child: MaterialApp.router(routerConfig: shellRouter.config()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel(t.v5.chatbot));
      await tester.pumpAndSettle();

      expect(find.byType(V5Toast), findsOneWidget);
      final toastBottom = tester.getBottomLeft(find.byType(V5Toast)).dy;
      // Plain bottom without tab bar would be 852 - (34 + 12) = 806; with tab bar it sits ~64px higher.
      expect(toastBottom, lessThan(756));
    },
  );

  testWidgets(
    'UiMode.change still switches routes even if the caller widget unmounts during save',
    (tester) async {
      final gate = Completer<void>();
      settings.pendingSetUseV5 = gate.future;
      final showCard = ValueNotifier<bool>(true);
      addTearDown(showCard.dispose);

      await pump(
        tester,
        Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: showCard,
            builder: (context, visible, _) => visible
                ? TextButton(
                    onPressed: () => UiMode.change(context, false),
                    child: const Text('SWITCH_UI'),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      );

      await tester.tap(find.text('SWITCH_UI'));
      await tester.pump();
      // Unmount the caller widget while setUseV5 is still awaiting.
      showCard.value = false;
      await tester.pump();
      expect(find.text('SWITCH_UI'), findsNothing);

      // Save completes -> root router captured pre-await still transitions to FeedRoute.
      gate.complete();
      await tester.pumpAndSettle();
      expect(settings.useV5, isFalse);
      expect(find.text(FeedRoute.name), findsOneWidget);
    },
  );
}
