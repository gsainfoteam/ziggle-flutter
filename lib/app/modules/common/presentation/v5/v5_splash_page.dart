import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:lottie/lottie.dart';
import 'package:ziggle/gen/assets.gen.dart';

import 'v5_lottie.dart';

/// v5 launch splash that continues seamlessly from the native splash screen.
///
/// The native splash renders a centered flame on `#FFFFFF`:
/// - iOS (`LaunchImage.png`, 256×256pt) & Android <= 11 (`splash.png`, 256×256dp):
///   flame ≈ 126×161pt centered at `(0, +4.0)`.
/// - Android 12+ (`android12splash.png`, 288×288dp):
///   flame ≈ 142×182dp centered at `(0, +4.5)` (`288 / 256 = 1.125×`).
///
/// `splash.lottie` (393×852, 60fps, 144 frames = 2.4s) places its frame-0 flame
/// at 125.5×160.0 centered at `(+0.4, +4.35)` — matching iOS/Android <= 11 at
/// 1:1 logical scale and Android 12+ at `1.125×`.
class V5SplashPage extends StatefulWidget {
  const V5SplashPage({super.key, this.android12Plus});

  /// Optional override (mainly for tests and previews).
  final bool? android12Plus;

  static const duration = Duration(milliseconds: 2400);
  static const canvasSize = Size(393, 852);
  static const _channel = MethodChannel('me.gistory.ziggle/splash');

  static LottieComposition? _cached;
  static Future<LottieComposition>? _loading;
  static bool _isAndroid12Plus = false;

  /// Scale factor applied to the 393×852 Lottie canvas so frame 0 overlaps the
  /// native splash flame on both iOS/Android <= 11 and Android 12+.
  static double nativeScale({required bool android12Plus}) =>
      android12Plus ? 288 / 256 : 1.0;

  /// Preloads `splash.lottie` and detects Android 12+ before `runApp` so the
  /// very first Flutter frame renders frame 0 without a blank flicker.
  static Future<void> preload() async {
    await Future.wait([_detectPlatform(), _loadComposition()]);
  }

  static Future<void> _detectPlatform() async {
    if (kIsWeb || !Platform.isAndroid) {
      _isAndroid12Plus = false;
      return;
    }
    try {
      final sdk = await _channel.invokeMethod<int>('getAndroidSdkInt');
      _isAndroid12Plus = (sdk ?? 31) >= 31;
    } catch (_) {
      _isAndroid12Plus = true;
    }
  }

  static Future<LottieComposition?> _loadComposition() async {
    if (_cached != null) return _cached;
    try {
      final composition = await (_loading ??= AssetLottie(
        Assets.lotties.splash,
        decoder: decodeDotLottie,
      ).load());
      _cached = composition;
      return composition;
    } catch (_) {
      _loading = null;
      return null;
    }
  }

  @override
  State<V5SplashPage> createState() => _V5SplashPageState();
}

class _V5SplashPageState extends State<V5SplashPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: V5SplashPage._cached?.duration ?? V5SplashPage.duration,
  );

  LottieComposition? _composition = V5SplashPage._cached;

  @override
  void initState() {
    super.initState();
    if (_composition != null) {
      _controller.forward(from: 0);
    } else {
      unawaited(_warmUp());
    }
  }

  Future<void> _warmUp() async {
    final composition = await V5SplashPage._loadComposition();
    if (!mounted || composition == null) return;
    _controller.duration = composition.duration;
    setState(() => _composition = composition);
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final android12Plus = widget.android12Plus ?? V5SplashPage._isAndroid12Plus;
    final scale = V5SplashPage.nativeScale(android12Plus: android12Plus);
    final width = V5SplashPage.canvasSize.width * scale;
    final height = V5SplashPage.canvasSize.height * scale;
    final composition = _composition;
    return ColoredBox(
      color: const Color(0xFFFFFFFF),
      child: Center(
        child: composition != null
            ? OverflowBox(
                maxWidth: width,
                maxHeight: height,
                child: SizedBox(
                  width: width,
                  height: height,
                  child: Lottie(
                    composition: composition,
                    controller: _controller,
                    fit: BoxFit.fill,
                  ),
                ),
              )
            : Assets.logo.transparent.image(
                width: 256 * scale,
                height: 256 * scale,
              ),
      ),
    );
  }
}
