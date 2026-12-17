import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:video_player/video_player.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/auth_bloc.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

class V5LoginPage extends StatefulWidget {
  const V5LoginPage({super.key, this.controllerBuilder});

  /// Optional factory for injecting a test [VideoPlayerController].
  final VideoPlayerController Function()? controllerBuilder;

  @override
  State<V5LoginPage> createState() => _V5LoginPageState();
}

class _V5LoginPageState extends State<V5LoginPage> with WidgetsBindingObserver {
  static const _fallbackVideoSize = Size(720, 1440);
  static const _white = Color(0xFFFFFFFF);

  late final VideoPlayerController _controller;
  bool _initialized = false;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller =
        widget.controllerBuilder?.call() ??
        VideoPlayerController.asset(
          Assets.videos.schoolyard,
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
        );
    unawaited(_initVideo());
  }

  Future<void> _initVideo() async {
    try {
      await _controller.initialize();
      if (!mounted || _disposed) return;
      await _controller.setLooping(true);
      await _controller.setVolume(0);
      await _controller.play();
      if (!mounted || _disposed) return;
      setState(() => _initialized = true);
    } catch (_) {
      // Keep the white fallback surface if video initialization fails.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_initialized || _disposed) return;
    if (state == AppLifecycleState.resumed) {
      unawaited(_controller.play());
    } else if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden) &&
        _controller.value.isPlaying) {
      unawaited(_controller.pause());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final videoSize = _controller.value.size;
    final effectiveSize =
        videoSize.width > 0 && videoSize.height > 0
            ? videoSize
            : _fallbackVideoSize;

    final topPadding = MediaQuery.paddingOf(context).top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _white,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedOpacity(
                    opacity: _initialized ? 1 : 0,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                    child: ClipRect(
                      child: FittedBox(
                        fit: BoxFit.cover,
                        alignment: Alignment.bottomCenter,
                        child: SizedBox(
                          width: effectiveSize.width,
                          height: effectiveSize.height,
                          child: VideoPlayer(_controller),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: topPadding + 24,
                    child: const IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x42000000), Color(0x00000000)],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 64,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0x00FFFFFF),
                              Color(0x99FFFFFF),
                              _white,
                            ],
                            stops: [0.0, 0.55, 1.0],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        spacing: 8,
                        children: [
                          Assets.icons.v5.logo.svg(height: 32),
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Assets.logo.long.svg(
                              height: 32,
                              colorFilter: const ColorFilter.mode(
                                V5.gray900,
                                BlendMode.srcIn,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text.rich(
                      context.t.promotion.ziggle(
                        red: (text) => TextSpan(
                          text: text,
                          style: V5.label16Semi.copyWith(color: V5.orange500),
                        ),
                      ),
                      textAlign: TextAlign.center,
                      style: V5.label16Semi.copyWith(color: V5.gray600),
                    ),
                    const SizedBox(height: 28),
                    BlocBuilder<AuthBloc, AuthState>(
                      builder: (context, state) => Semantics(
                        identifier: 'login.button',
                        child: V5Button(
                          label: context.t.user.account.login,
                          size: V5ButtonSize.large,
                          loading: state.maybeWhen(
                            orElse: () => false,
                            loading: () => true,
                          ),
                          onPressed: () => context.read<AuthBloc>().add(
                            const AuthEvent.login(source: PageSource.login),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
