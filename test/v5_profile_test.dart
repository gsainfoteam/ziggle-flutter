import 'package:auto_route/auto_route.dart';
import 'package:flutter/cupertino.dart';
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
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_dialog.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_navigation_bar.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_navigation_bar.dart';
import 'package:ziggle/app/modules/core/data/repositories/mock_analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/enums/api_channel.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/repositories/api_channel_repository.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_list_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_list_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_page.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/modules/user/domain/repositories/developer_option_repository.dart';
import 'package:ziggle/app/modules/user/domain/repositories/notification_setting_repository.dart';
import 'package:ziggle/app/modules/user/domain/repositories/user_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/auth_bloc.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/developer_option_bloc.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/app/modules/user/presentation/pages/profile_page.dart';
import 'package:ziggle/app/modules/user/presentation/v5/v5_menu.dart';
import 'package:ziggle/app/modules/user/presentation/v5/v5_profile_page.dart';
import 'package:ziggle/app/modules/user/presentation/v5/v5_setting_page.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/strings.g.dart';

class _UserRepository implements UserRepository {
  @override
  Stream<UserEntity?> get me => const Stream.empty();
  @override
  Future<UserEntity?> refetchMe() async => null;
  @override
  Future<void> consent() async {}
  @override
  Future<void> withdraw() async {}
}

class _UserBloc extends UserBloc {
  _UserBloc() : super(_UserRepository(), MockAnalyticsRepository());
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
  Future<void> setUseV5(bool enabled) async => useV5 = enabled;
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
  @override
  Future<NoticeListEntity> getNotices({
    int? offset,
    int? limit,
    String? search,
    List<String> tags = const [],
    NoticeType type = NoticeType.all,
    String? groupId,
  }) async => NoticeListEntity(total: 0, list: []);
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
    for (final name in [FeedRoute.name, ListRoute.name, WithdrawRoute.name])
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
    userBloc = _UserBloc()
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
    expect(find.text(WithdrawRoute.name), findsOneWidget);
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
}
