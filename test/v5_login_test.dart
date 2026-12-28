import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/auth/domain/repositories/auth_repository.dart';
import 'package:ziggle/app/modules/auth/presentation/pages/login_page.dart';
import 'package:ziggle/app/modules/auth/presentation/v5/v5_login_page.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_toast.dart';
import 'package:ziggle/app/modules/core/data/repositories/mock_analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/enums/api_channel.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/repositories/api_channel_repository.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/modules/user/domain/repositories/user_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/auth_bloc.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/app/router.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

class _FakeVideoPlayerPlatform extends VideoPlayerPlatform
    with MockPlatformInterfaceMixin {
  int _nextId = 1;
  final calls = <String>[];
  final controllers = <int, StreamController<VideoEvent>>{};
  Completer<void>? initializationGate;
  bool looping = false;
  double volume = 1.0;
  bool mixWithOthers = false;

  @override
  Future<void> init() async {
    calls.add('init');
  }

  @override
  Future<int?> create(DataSource dataSource) async {
    final id = _nextId++;
    calls.add('create:${dataSource.asset}');
    late final StreamController<VideoEvent> stream;
    stream = StreamController<VideoEvent>.broadcast(
      onListen: () {
        scheduleMicrotask(() async {
          if (initializationGate case final gate?) await gate.future;
          if (!stream.isClosed) {
            stream.add(
              VideoEvent(
                eventType: VideoEventType.initialized,
                duration: const Duration(seconds: 15),
                size: const Size(720, 1440),
              ),
            );
          }
        });
      },
    );
    controllers[id] = stream;
    return id;
  }

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {
    this.mixWithOthers = mixWithOthers;
    calls.add('mixWithOthers:$mixWithOthers');
  }

  @override
  Future<void> setLooping(int textureId, bool looping) async {
    this.looping = looping;
    calls.add('loop:$looping');
  }

  @override
  Future<void> setVolume(int textureId, double volume) async {
    this.volume = volume;
    calls.add('volume:$volume');
  }

  @override
  Future<void> play(int textureId) async {
    calls.add('play');
  }

  @override
  Future<void> pause(int textureId) async {
    calls.add('pause');
  }

  @override
  Future<void> seekTo(int textureId, Duration position) async {}

  @override
  Future<void> setPlaybackSpeed(int textureId, double speed) async {}

  @override
  Future<Duration> getPosition(int textureId) async => Duration.zero;

  @override
  Future<void> dispose(int textureId) async {
    calls.add('dispose');
    await controllers.remove(textureId)?.close();
  }

  @override
  Stream<VideoEvent> videoEventsFor(int textureId) =>
      controllers[textureId]!.stream;

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      ColoredBox(key: ValueKey('video-${options.playerId}'), color: Colors.black12);
}

class _AuthRepo extends Fake implements AuthRepository {
  int loginCount = 0;

  @override
  Stream<bool> get isSignedIn => const Stream.empty();

  @override
  Future<void> login() async {
    loginCount++;
  }
}

class _UserRepo extends Fake implements UserRepository {
  @override
  Stream<UserEntity?> get me => const Stream.empty();

  @override
  Future<UserEntity?> refetchMe() async => null;
}

class _Settings extends Fake implements HiveSettingRepository {
  @override
  bool useV5 = true;
}

void main() {
  late _FakeVideoPlayerPlatform fakeVideo;
  late VideoPlayerPlatform originalPlatform;
  late _AuthRepo authRepo;
  late AuthBloc authBloc;
  late UserBloc userBloc;
  late _Settings settings;

  setUpAll(() async {
    await LocaleSettings.setLocale(AppLocale.ko);
  });

  setUp(() {
    originalPlatform = VideoPlayerPlatform.instance;
    fakeVideo = _FakeVideoPlayerPlatform();
    VideoPlayerPlatform.instance = fakeVideo;

    authRepo = _AuthRepo();
    authBloc = AuthBloc(authRepo, MockAnalyticsRepository());
    userBloc = UserBloc(_UserRepo(), MockAnalyticsRepository());
    settings = _Settings();
    sl
      ..registerSingleton<AnalyticsRepository>(MockAnalyticsRepository())
      ..registerSingleton<HiveSettingRepository>(settings)
      ..registerSingleton<AuthBloc>(authBloc)
      ..registerSingleton<UserBloc>(userBloc);
  });

  tearDown(() async {
    VideoPlayerPlatform.instance = originalPlatform;
    await Future.wait([authBloc.close(), userBloc.close()]);
    await sl.reset();
  });

  testWidgets(
    'V5LoginPage autoplays muted looping schoolyard video, handles lifecycle, and triggers login',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        TranslationProvider(
          child: BlocProvider<AuthBloc>.value(
            value: authBloc,
            child: const MaterialApp(home: V5LoginPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(fakeVideo.calls, contains('create:${Assets.videos.schoolyard}'));
      expect(fakeVideo.looping, isTrue);
      expect(fakeVideo.volume, 0.0);
      expect(fakeVideo.mixWithOthers, isTrue);
      expect(fakeVideo.calls.where((c) => c == 'play'), hasLength(1));

      // Video uses cover + bottomCenter so the upper sky crops first.
      final fitted = tester.widget<FittedBox>(find.byType(FittedBox).first);
      expect(fitted.fit, BoxFit.cover);
      expect(fitted.alignment, Alignment.bottomCenter);

      // Bottom area uses V5Button L (52px) and triggers AuthEvent.login.
      final buttonFinder = find.byType(V5Button);
      expect(buttonFinder, findsOneWidget);
      expect(tester.getSize(buttonFinder).height, 52);
      expect(find.bySemanticsIdentifier('login.button'), findsOneWidget);

      await tester.tap(buttonFinder);
      await tester.pump(const Duration(milliseconds: 150));
      expect(authRepo.loginCount, 1);

      // App backgrounding pauses and resuming restarts playback.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(fakeVideo.calls.last, 'pause');

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(fakeVideo.calls.last, 'play');

      // Disposing the screen disposes the video controller.
      await tester.pumpWidget(const SizedBox.shrink());
      expect(find.byType(V5LoginPage), findsNothing);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(fakeVideo.calls, contains('dispose'));
    },
  );

  for (final state in [AppLifecycleState.hidden, AppLifecycleState.paused]) {
    testWidgets(
      'V5LoginPage defers playback when $state during initialization',
      (tester) async {
        final binding = tester.binding;
        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        addTearDown(() {
          binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        });
        final gate = fakeVideo.initializationGate = Completer<void>();
        await tester.pumpWidget(
          TranslationProvider(
            child: BlocProvider<AuthBloc>.value(
              value: authBloc,
              child: const MaterialApp(home: V5LoginPage()),
            ),
          ),
        );
        expect(fakeVideo.controllers, hasLength(1));
        binding.handleAppLifecycleStateChanged(state);
        gate.complete();
        await tester.pump();

        expect(fakeVideo.looping, isTrue);
        expect(fakeVideo.volume, 0.0);
        expect(fakeVideo.calls, isNot(contains('play')));

        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        expect(fakeVideo.calls.where((call) => call == 'play'), hasLength(1));

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('AppRouter selects V5LoginPage in v5 mode and LoginPage in classic mode', (
    tester,
  ) async {
    Future<void> pumpLogin({required bool useV5}) async {
      settings.useV5 = useV5;
      final router = AppRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        TranslationProvider(
          child: BlocProvider<AuthBloc>.value(
            value: authBloc,
            child: MaterialApp.router(
              routerConfig: router.config(
                deepLinkBuilder: (_) => const DeepLink([LoginRoute()]),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
    }

    await pumpLogin(useV5: true);
    expect(find.byType(V5LoginPage), findsOneWidget);
    expect(find.byType(LoginPage), findsNothing);

    await pumpLogin(useV5: false);
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.byType(V5LoginPage), findsNothing);

    // Classic LoginPage has a periodic timer in _BoardAnimation; dispose cleanly.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
    'V5LoginPage keeps ergonomic bottom margin across safe areas and uniform gray600 tagline',
    (tester) async {
      Future<void> pumpWithInsets({
        required Size size,
        required double bottomInset,
      }) async {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          TranslationProvider(
            child: BlocProvider<AuthBloc>.value(
              value: authBloc,
              child: MaterialApp(
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    padding: EdgeInsets.only(top: 59, bottom: bottomInset),
                  ),
                  child: child!,
                ),
                home: const V5LoginPage(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      addTearDown(() => tester.binding.setSurfaceSize(null));

      // Home-indicator iPhone (iPhone 16: 393x852, bottom safe area 34pt).
      await pumpWithInsets(size: const Size(393, 852), bottomInset: 34);
      var buttonRect = tester.getRect(find.byType(V5Button));
      expect(852 - buttonRect.bottom, 62.0); // 34 safe area + 28 margin (>= 56)

      // Video overlaps behind the top of the bottom white panel for seamless fade.
      final videoRect = tester.getRect(find.byType(ClipRect).first);
      final taglineFinder = find.text('지스트의 모든 공지를 한눈에', findRichText: true);
      expect(taglineFinder, findsOneWidget);
      final taglineRect = tester.getRect(taglineFinder);
      expect(videoRect.bottom, greaterThan(taglineRect.top - 50));

      // Tagline uses uniform V5.gray600 with no orange500 accent span.
      final taglineWidget = tester.widget<RichText>(taglineFinder);
      expect(taglineWidget.text.style?.color, V5.gray600);
      taglineWidget.text.visitChildren((span) {
        expect(span.style?.color, isNot(V5.orange500));
        return true;
      });

      // Home-button iPhone (iPhone SE: 375x667, bottom safe area 0pt).
      await pumpWithInsets(size: const Size(375, 667), bottomInset: 0);
      buttonRect = tester.getRect(find.byType(V5Button));
      expect(667 - buttonRect.bottom, 32.0);

      // Android 3-button nav bar (393x852, bottom safe area 48pt).
      await pumpWithInsets(size: const Size(393, 852), bottomInset: 48);
      buttonRect = tester.getRect(find.byType(V5Button));
      expect(852 - buttonRect.bottom, 76.0); // 48 nav bar + 28 margin

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    },
  );

  testWidgets(
    'hidden five-tap logo gesture opens password dialog and toggles API channel when valid',
    (tester) async {
      final channelRepo = _ChannelRepo();
      sl.registerSingleton<ApiChannelRepository>(channelRepo);
      addTearDown(V5Toast.dismiss);

      await tester.pumpWidget(
        TranslationProvider(
          child: BlocProvider<AuthBloc>.value(
            value: authBloc,
            child: MaterialApp(
              home: V5LoginPage(passwordValidator: (p) => p == 'secret'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final logo = find.byKey(const ValueKey('v5_login_logo'));
      for (var i = 0; i < 5; i++) {
        await tester.tap(logo);
        await tester.pump();
      }
      await tester.pumpAndSettle();

      // Wrong password does not toggle channel.
      expect(find.text('enter password'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'wrong');
      await tester.tap(find.text(t.common.confirm));
      await tester.pumpAndSettle();
      expect(channelRepo.toggles, 0);

      // Correct password toggles channel and shows confirmation toast.
      for (var i = 0; i < 5; i++) {
        await tester.tap(logo);
        await tester.pump();
      }
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'secret');
      await tester.tap(find.text(t.common.confirm));
      await tester.pumpAndSettle();

      expect(channelRepo.toggles, 1);
      expect(
        find.widgetWithText(
          V5Toast,
          'current using ${ApiChannel.staging.ziggleBaseUrl}',
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    },
  );
}

class _ChannelRepo extends Fake implements ApiChannelRepository {
  int toggles = 0;

  @override
  ApiChannel toggleChannel() {
    toggles++;
    return ApiChannel.staging;
  }
}
