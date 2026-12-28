import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:rxdart/rxdart.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/auth/domain/repositories/auth_repository.dart';
import 'package:ziggle/app/modules/common/presentation/v5/ui_mode.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_lottie.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_splash_page.dart';
import 'package:ziggle/app/modules/core/data/repositories/mock_analytics_repository.dart';
import 'package:ziggle/app/modules/splash/presentation/pages/splash_page.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/modules/user/domain/repositories/user_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/auth_bloc.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/app/router.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/assets.gen.dart';

class _Settings extends Fake implements HiveSettingRepository {
  @override
  bool useV5 = true;
  @override
  bool v5PromptShown = true;
  @override
  Future<void> setUseV5(bool enabled) async {
    useV5 = enabled;
    if (enabled) v5PromptShown = true;
  }

  @override
  Future<void> setV5PromptShown(bool shown) async => v5PromptShown = shown;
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

class _TestRouter extends AppRouter {
  @override
  List<AutoRoute> get routes {
    final real = super.routes;
    final splash = real.singleWhere((r) => r.name == SplashRoute.name);
    final home = real.singleWhere(
      (r) => r.name == ZiggleBottomNavigationRoute.name,
    );
    return [
      splash,
      AutoRoute(
        path: '/home',
        type: home.type,
        page: PageInfo(
          ZiggleBottomNavigationRoute.name,
          builder: (_) => const AutoRouter(),
        ),
        children: [
          AutoRoute(
            path: 'feed',
            page: PageInfo(
              FeedRoute.name,
              builder: (_) => const Scaffold(body: Text('HOME')),
            ),
          ),
        ],
      ),
    ];
  }
}

void main() {
  late _Settings settings;
  late _AuthBloc auth;
  late _UserBloc user;

  setUp(() {
    settings = _Settings();
    auth = _AuthBloc();
    user = _UserBloc();
    sl
      ..registerSingleton<HiveSettingRepository>(settings)
      ..registerSingleton<AuthBloc>(auth)
      ..registerSingleton<UserBloc>(user);
  });

  tearDown(() async {
    await Future.wait([auth.close(), user.close()]);
    await sl.reset();
  });

  test('decodeDotLottie parses splash.lottie (393x852, 2.4s)', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final data = await rootBundle.load(Assets.lotties.splash);
    final composition = await decodeDotLottie(data.buffer.asUint8List());
    expect(composition, isNotNull);
    expect(composition!.bounds.width, 393);
    expect(composition.bounds.height, 852);
    expect(composition.duration.inMilliseconds, 2400);
  });

  testWidgets(
    'V5SplashPage matches native scale, plays once without tap-skip, and holds last frame',
    (tester) async {
      await tester.runAsync(() => V5SplashPage.preload());
      await tester.pumpWidget(const V5SplashPage(android12Plus: false));
      await tester.pump();

      final bg = tester.widget<ColoredBox>(find.byType(ColoredBox));
      expect(bg.color, const Color(0xFFFFFFFF));
      expect(find.byType(Lottie), findsOneWidget);
      expect(tester.getSize(find.byType(Lottie)), const Size(393, 852));

      // Tapping mid-playback does not skip or stop the animation.
      await tester.pump(const Duration(milliseconds: 800));
      await tester.tap(find.byType(V5SplashPage));
      await tester.pump();
      final mid = tester.widget<Lottie>(find.byType(Lottie)).controller!.value;
      expect(mid, inInclusiveRange(0.25, 0.5));

      // After 2.4s it holds on the final frame (value == 1.0, no repeat).
      await tester.pump(const Duration(milliseconds: 2200));
      expect(
        tester.widget<Lottie>(find.byType(Lottie)).controller!.value,
        1.0,
      );

      // Android 12+ scales the 393x852 canvas by 288/256 (1.125x).
      await tester.pumpWidget(const V5SplashPage(android12Plus: true));
      await tester.pump();
      expect(
        tester.getSize(find.byType(Lottie)),
        const Size(393 * 288 / 256, 852 * 288 / 256),
      );
    },
  );

  testWidgets('v5 router waits full 2.4s when init finishes early and fades to home', (
    tester,
  ) async {
    await tester.runAsync(() => V5SplashPage.preload());
    auth.set(const AuthState.authenticated());
    user.changeUser(_consentedUser);

    final router = _TestRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router.config(
          reevaluateListenable: ReevaluateListenable.stream(
            MergeStream([auth.stream, user.stream]),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(V5SplashPage), findsOneWidget);
    expect(find.byType(SplashPage), findsNothing);

    // Still playing splash at 1.5s (past classic 1s minimum).
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.byType(V5SplashPage), findsOneWidget);
    expect(find.text('HOME'), findsNothing);

    // At 2.4s, transitions to home with a FadeTransition.
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(FadeTransition), findsWidgets);
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
    expect(find.byType(V5SplashPage), findsNothing);
  });

  testWidgets('v5 router holds splash last frame until late user load completes', (
    tester,
  ) async {
    await tester.runAsync(() => V5SplashPage.preload());
    auth.set(const AuthState.authenticated());

    final router = _TestRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router.config(
          reevaluateListenable: ReevaluateListenable.stream(
            MergeStream([auth.stream, user.stream]),
          ),
        ),
      ),
    );
    await tester.pump();

    // Past 2.4s while user is still loading: stays on V5SplashPage at final frame.
    await tester.pump(const Duration(milliseconds: 3000));
    expect(find.byType(V5SplashPage), findsOneWidget);
    expect(
      tester.widget<Lottie>(find.byType(Lottie)).controller!.value,
      1.0,
    );

    user.changeUser(_consentedUser);
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('classic mode keeps original SplashPage and 1s minimum', (
    tester,
  ) async {
    settings.useV5 = false;
    auth.set(const AuthState.authenticated());
    user.changeUser(_consentedUser);

    final router = _TestRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router.config(
          reevaluateListenable: ReevaluateListenable.stream(
            MergeStream([auth.stream, user.stream]),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(SplashPage), findsOneWidget);
    expect(find.byType(V5SplashPage), findsNothing);

    await tester.pump(AppRouter.splashMinimum);
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets(
    'enabling v5 replays V5SplashPage and fades to home; disabling switches immediately',
    (tester) async {
      await tester.runAsync(() => V5SplashPage.preload());
      settings.useV5 = false;
      auth.set(const AuthState.authenticated());
      user.changeUser(_consentedUser);

      final router = _TestRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router.config(
            reevaluateListenable: ReevaluateListenable.stream(
              MergeStream([auth.stream, user.stream]),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(AppRouter.splashMinimum);
      await tester.pumpAndSettle();
      expect(find.text('HOME'), findsOneWidget);

      // Turning on v5 replays V5SplashPage for 2.4s, then fades into home.
      final homeContext = tester.element(find.text('HOME'));
      unawaited(UiMode.change(homeContext, true));
      await tester.pump();
      await tester.pump();
      expect(find.byType(V5SplashPage), findsOneWidget);
      expect(find.text('HOME'), findsNothing);

      // Still on V5SplashPage mid-animation.
      await tester.pump(const Duration(milliseconds: 1200));
      expect(find.byType(V5SplashPage), findsOneWidget);

      // After 2.4s total, fades to home with FadeTransition.
      await tester.pump(const Duration(milliseconds: 1250));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(FadeTransition), findsWidgets);
      await tester.pumpAndSettle();
      expect(find.text('HOME'), findsOneWidget);
      expect(find.byType(V5SplashPage), findsNothing);

      // Turning off v5 switches straight to home without replaying splash.
      final v5HomeContext = tester.element(find.text('HOME'));
      unawaited(UiMode.change(v5HomeContext, false));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byType(V5SplashPage), findsNothing);
      expect(find.byType(SplashPage), findsNothing);
      expect(find.text('HOME'), findsOneWidget);
    },
  );
}
