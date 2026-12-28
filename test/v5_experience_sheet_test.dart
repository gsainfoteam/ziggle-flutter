import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxdart/rxdart.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/auth/domain/repositories/auth_repository.dart';
import 'package:ziggle/app/modules/common/presentation/pages/ziggle_bottom_navigation_page.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_experience_sheet.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_navigation_bar.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_splash_page.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_survey_sheet.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/native_tab_bar_overlay.dart';
import 'package:ziggle/app/modules/core/data/repositories/mock_analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_notice_card.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';
import 'package:ziggle/app/modules/user/data/repositories/v5_survey_repository.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/modules/user/domain/repositories/user_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/auth_bloc.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/app/router.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/strings.g.dart';

class _Settings extends Fake implements HiveSettingRepository {
  @override
  bool useV5 = false;

  @override
  bool v5PromptShown = false;

  int setV5PromptShownCalls = 0;

  @override
  Future<void> setUseV5(bool enabled) async {
    useV5 = enabled;
    if (enabled) v5PromptShown = true;
  }

  @override
  Future<void> setV5PromptShown(bool shown) async {
    setV5PromptShownCalls++;
    v5PromptShown = shown;
  }
}

class _AuthRepo extends Fake implements AuthRepository {}

class _AuthBloc extends AuthBloc {
  _AuthBloc() : super(_AuthRepo(), MockAnalyticsRepository());
  void set(AuthState state) => emit(state);
}

class _UserRepo extends Fake implements UserRepository {
  @override
  Stream<UserEntity?> get me => const Stream.empty();
  @override
  Future<UserEntity?> refetchMe() async => null;
}

class _UserBloc extends UserBloc {
  _UserBloc() : super(_UserRepo(), MockAnalyticsRepository());
  void changeUser(UserEntity? user) => emit(UserState.done(user));
}

final _consentedUser = UserEntity(
  uuid: 'u1',
  name: 'Kim',
  email: 'kim@example.org',
  studentId: null,
  consent: DateTime(2026),
);

final _unconsentedUser = UserEntity(
  uuid: 'u2',
  name: 'Lee',
  email: 'lee@example.org',
  studentId: null,
  consent: null,
);

PageInfo _placeholder(String name, String label) =>
    PageInfo(name, builder: (_) => Scaffold(body: Center(child: Text(label))));

class _ShellRouter extends RootStackRouter {
  @override
  List<AutoRoute> get routes => [
    AutoRoute(
      path: '/',
      page: ZiggleBottomNavigationRoute.page,
      children: [
        AutoRoute(
          path: 'feed',
          page: _placeholder(FeedRoute.name, 'CLASSIC_FEED'),
        ),
        AutoRoute(
          path: 'category',
          page: _placeholder(CategoryRoute.name, 'CLASSIC_CATEGORY'),
        ),
        AutoRoute(
          path: 'profile',
          page: _placeholder(ProfileRoute.name, 'CLASSIC_PROFILE'),
        ),
        AutoRoute(
          path: 'bookmarks',
          page: _placeholder(V5BookmarksRoute.name, 'V5_BOOKMARKS'),
        ),
      ],
    ),
    AutoRoute(path: '/cover', page: _placeholder('CoverRoute', 'COVER_SCREEN')),
  ];
}

class _FullFlowRouter extends AppRouter {
  @override
  List<AutoRoute> get routes => [
    for (final route in super.routes)
      if (route.path == '/home')
        AutoRoute(
          path: '/home',
          page: ZiggleBottomNavigationRoute.page,
          children: [
            AutoRoute(
              path: 'feed',
              page: _placeholder(FeedRoute.name, 'HOME_FEED'),
            ),
            AutoRoute(
              path: 'category',
              page: _placeholder(CategoryRoute.name, 'HOME_CATEGORY'),
            ),
            AutoRoute(
              path: 'mypage',
              page: _placeholder(ProfileRoute.name, 'HOME_PROFILE'),
            ),
            AutoRoute(
              path: 'bookmarks',
              page: _placeholder(V5BookmarksRoute.name, 'HOME_BOOKMARKS'),
            ),
          ],
        )
      else if (route.path == '/login')
        AutoRoute(
          path: '/login',
          page: _placeholder(LoginRoute.name, 'LOGIN_SCREEN'),
        )
      else if (route.path == '/consent')
        AutoRoute(
          path: '/consent',
          page: _placeholder(ConsentRoute.name, 'CONSENT_SCREEN'),
        )
      else
        route,
  ];
}

void main() {
  late _Settings settings;
  late _AuthBloc auth;
  late _UserBloc user;

  setUp(() async {
    await sl.reset();
    await LocaleSettings.setLocale(AppLocale.ko);
    V5NavigationBar.debugIsNative = false;
    settings = _Settings();
    auth = _AuthBloc();
    user = _UserBloc();
    sl
      ..registerSingleton<AnalyticsRepository>(MockAnalyticsRepository())
      ..registerSingleton<HiveSettingRepository>(settings)
      ..registerSingleton<AuthBloc>(auth)
      ..registerSingleton<UserBloc>(user);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });

  tearDown(() async {
    V5NavigationBar.debugIsNative = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    await auth.close();
    await user.close();
    await sl.reset();
  });

  Future<void> pumpShell(WidgetTester tester) async {
    final router = _ShellRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: BlocProvider<UserBloc>.value(
          value: user,
          child: MaterialApp.router(routerConfig: router.config()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows once on first classic launch and marks flag immediately', (
    tester,
  ) async {
    settings
      ..useV5 = false
      ..v5PromptShown = false;

    await pumpShell(tester);

    expect(find.byType(V5ExperienceSheet), findsOneWidget);
    expect(find.text('새로운 UI를 시험해 보시겠어요?'), findsOneWidget);
    expect(find.text('새로워진 공지 작성'), findsOneWidget);
    expect(find.text('북마크 탭에서 저장한 공지 모아 보기'), findsOneWidget);
    expect(find.text('새 UI 사용해 보기'), findsOneWidget);
    expect(find.text('다음에 할게요'), findsOneWidget);
    expect(settings.v5PromptShown, isTrue);
    expect(settings.setV5PromptShownCalls, 1);

    // Dismissing and relaunching does not show the sheet again.
    await tester.tap(find.text('다음에 할게요'));
    await tester.pumpAndSettle();
    expect(find.byType(V5ExperienceSheet), findsNothing);
    expect(settings.useV5, isFalse);

    await pumpShell(tester);
    expect(find.byType(V5ExperienceSheet), findsNothing);
  });

  testWidgets('does not show for existing v5 users and persists flag as true', (
    tester,
  ) async {
    settings
      ..useV5 = true
      ..v5PromptShown = false;

    await pumpShell(tester);

    expect(find.byType(V5ExperienceSheet), findsNothing);
    expect(settings.v5PromptShown, isTrue);
    expect(settings.setV5PromptShownCalls, 1);

    // Even if user later switches back to classic, prompt stays suppressed.
    settings.useV5 = false;
    await pumpShell(tester);
    expect(find.byType(V5ExperienceSheet), findsNothing);
  });

  testWidgets('does not show over splash, login, or consent screens', (
    tester,
  ) async {
    settings
      ..useV5 = false
      ..v5PromptShown = false;

    final router = _FullFlowRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: BlocProvider<UserBloc>.value(
          value: user,
          child: MaterialApp.router(
            routerConfig: router.config(
              reevaluateListenable: ReevaluateListenable.stream(
                MergeStream([auth.stream, user.stream]),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    // On splash: not shown.
    expect(find.byType(V5ExperienceSheet), findsNothing);
    expect(settings.v5PromptShown, isFalse);

    // On login: not shown.
    auth.set(const AuthState.unauthenticated());
    user.changeUser(null);
    await tester.pump(AppRouter.splashMinimum);
    await tester.pumpAndSettle();
    expect(find.text('LOGIN_SCREEN'), findsOneWidget);
    expect(find.byType(V5ExperienceSheet), findsNothing);
    expect(settings.v5PromptShown, isFalse);

    // On consent: not shown.
    auth.set(const AuthState.authenticated());
    user.changeUser(_unconsentedUser);
    await tester.pumpAndSettle();
    expect(find.text('CONSENT_SCREEN'), findsOneWidget);
    expect(find.byType(V5ExperienceSheet), findsNothing);
    expect(settings.v5PromptShown, isFalse);

    // Once consented and Home mounts: shown!
    user.changeUser(_consentedUser);
    await tester.pumpAndSettle();
    expect(find.byType(V5ExperienceSheet), findsOneWidget);
    expect(settings.v5PromptShown, isTrue);
  });

  testWidgets('tapping Try Now closes sheet and replays v5 splash into v5 home', (
    tester,
  ) async {
    await tester.runAsync(() => V5SplashPage.preload());
    settings
      ..useV5 = false
      ..v5PromptShown = false;
    auth.set(const AuthState.authenticated());
    user.changeUser(_consentedUser);

    final router = _FullFlowRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: BlocProvider<UserBloc>.value(
          value: user,
          child: MaterialApp.router(
            routerConfig: router.config(
              reevaluateListenable: ReevaluateListenable.stream(
                MergeStream([auth.stream, user.stream]),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(AppRouter.splashMinimum);
    await tester.pumpAndSettle();

    expect(find.byType(V5ExperienceSheet), findsOneWidget);

    await tester.tap(find.text('새 UI 사용해 보기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(settings.useV5, isTrue);
    expect(find.byType(V5ExperienceSheet), findsNothing);
    expect(find.byType(V5SplashPage), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2450));
    await tester.pumpAndSettle();
    expect(find.byType(V5SplashPage), findsNothing);
    expect(find.byType(ZiggleBottomNavigationPage), findsOneWidget);
    expect(find.byType(V5ExperienceSheet), findsNothing);
  });

  testWidgets('tapping scrim outside dismisses sheet without enabling v5', (
    tester,
  ) async {
    settings
      ..useV5 = false
      ..v5PromptShown = false;

    await pumpShell(tester);
    expect(find.byType(V5ExperienceSheet), findsOneWidget);

    // Tap near the top of the screen (scrim area above the bottom sheet).
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(find.byType(V5ExperienceSheet), findsNothing);
    expect(settings.useV5, isFalse);
    expect(settings.v5PromptShown, isTrue);
  });

  testWidgets('swiping down dismisses sheet without enabling v5', (
    tester,
  ) async {
    settings
      ..useV5 = false
      ..v5PromptShown = false;

    await pumpShell(tester);
    expect(find.byType(V5ExperienceSheet), findsOneWidget);

    await tester.drag(find.byType(V5ExperienceSheet), const Offset(0, 400));
    await tester.pumpAndSettle();

    expect(find.byType(V5ExperienceSheet), findsNothing);
    expect(settings.useV5, isFalse);
    expect(settings.v5PromptShown, isTrue);
  });

  testWidgets('mini phone preview reuses V5 widgets and never attaches native bar', (
    tester,
  ) async {
    V5NavigationBar.debugIsNative = true;

    await tester.pumpWidget(
      TranslationProvider(
        child: const MaterialApp(home: Scaffold(body: V5ExperienceSheet())),
      ),
    );
    await tester.pump();

    expect(find.byType(V5NoticeCard), findsOneWidget);
    expect(find.byType(V5NavigationBar), findsOneWidget);
    expect(find.byType(NativeTabBarOverlay), findsNothing);
    expect(find.text('전체'), findsNothing);
    expect(find.text('학사 · 하우스'), findsNothing);
  });

  testWidgets(
    'defers pending revert survey while covered by another route and shows once on return',
    (tester) async {
      settings
        ..useV5 = false
        ..v5PromptShown = false;
      final surveyRepo = V5SurveyRepository.inMemory();
      sl.registerSingleton<V5SurveyRepository>(surveyRepo);
      surveyRepo.scheduleRevertPromptIfNeeded();

      final router = _ShellRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        TranslationProvider(
          child: BlocProvider<UserBloc>.value(
            value: user,
            child: MaterialApp.router(
              routerConfig: router.config(
                deepLinkBuilder: (_) => const DeepLink([
                  ZiggleBottomNavigationRoute(),
                  PageRouteInfo('CoverRoute'),
                ]),
                navigatorObservers: () => [AutoRouteObserver()],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // While another route covers the home shell, neither sheet opens and the
      // pending revert prompt stays intact.
      expect(find.text('COVER_SCREEN'), findsOneWidget);
      expect(find.byType(V5RevertSurveySheet), findsNothing);
      expect(find.byType(V5ExperienceSheet), findsNothing);
      expect(surveyRepo.snapshot.revertShown, isFalse);

      // Returning to the home shell triggers didPopNext and shows the revert
      // survey once (without opening V5ExperienceSheet simultaneously).
      router.maybePop();
      await tester.pumpAndSettle();

      expect(find.byType(V5RevertSurveySheet), findsOneWidget);
      expect(find.byType(V5ExperienceSheet), findsNothing);
      expect(surveyRepo.snapshot.revertShown, isTrue);

      // Dismissing and covering/uncovering again never re-opens the sheet.
      await tester.tap(find.bySemanticsLabel('닫기'));
      await tester.pumpAndSettle();
      expect(find.byType(V5RevertSurveySheet), findsNothing);

      unawaited(router.push(const PageRouteInfo('CoverRoute')));
      await tester.pumpAndSettle();
      router.maybePop();
      await tester.pumpAndSettle();

      expect(find.byType(V5RevertSurveySheet), findsNothing);
    },
  );

  test('all four locales define v5.prompt strings and reference My Info (not Settings)', () async {
    const expectedMyInfo = {
      AppLocale.ko: '내 정보',
      AppLocale.en: 'My Info',
      AppLocale.jp: '自分の情報',
      AppLocale.ru: 'Моя информация',
    };
    const staleSettings = {
      AppLocale.ko: '설정',
      AppLocale.en: 'Settings',
      AppLocale.jp: '設定',
      AppLocale.ru: 'Настройках',
    };
    for (final locale in AppLocale.values) {
      final prompt = (await locale.build()).v5.prompt;
      expect(prompt.badge, isNotEmpty);
      expect(prompt.title, isNotEmpty);
      expect(prompt.description, contains(expectedMyInfo[locale]!));
      expect(prompt.description, isNot(contains(staleSettings[locale]!)));
      expect(prompt.highlightWrite, isNotEmpty);
      expect(prompt.highlightBookmark, isNotEmpty);
      expect(prompt.tryNow, isNotEmpty);
      expect(prompt.later, isNotEmpty);
      expect(prompt.previewAuthor, isNotEmpty);
      expect(prompt.previewTitle, isNotEmpty);
      expect(prompt.previewBody, isNotEmpty);
    }
  });

  testWidgets('shows the experience prompt after an initial cover closes', (
    tester,
  ) async {
    final router = _ShellRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: BlocProvider<UserBloc>.value(
          value: user,
          child: MaterialApp.router(
            routerConfig: router.config(
              deepLinkBuilder: (_) => const DeepLink([
                ZiggleBottomNavigationRoute(),
                PageRouteInfo('CoverRoute'),
              ]),
              navigatorObservers: () => [AutoRouteObserver()],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(V5ExperienceSheet), findsNothing);
    expect(settings.setV5PromptShownCalls, 0);

    await router.maybePop();
    await tester.pumpAndSettle();
    expect(find.byType(V5ExperienceSheet), findsOneWidget);
    expect(settings.setV5PromptShownCalls, 1);
  });
}
