import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:video_player/video_player.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_dialog.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/core/domain/repositories/api_channel_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/auth_bloc.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

bool _isValidChannelPassword(String password) {
  final bytes = utf8.encode(password);
  final digest = sha1.convert(bytes).toString();
  return digest == 'bf782aa0b57c80e2b10b2f195327a32f60e250af';
}

class V5LoginPage extends StatefulWidget {
  const V5LoginPage({
    super.key,
    this.controllerBuilder,
    @visibleForTesting this.passwordValidator,
  });

  /// Optional factory for injecting a test [VideoPlayerController].
  final VideoPlayerController Function()? controllerBuilder;

  /// Optional override for testing the hidden API channel switch password check.
  final bool Function(String password)? passwordValidator;

  @override
  State<V5LoginPage> createState() => _V5LoginPageState();
}

class _V5LoginPageState extends State<V5LoginPage> with WidgetsBindingObserver {
  static const _fallbackVideoSize = Size(720, 1440);
  static const _white = Color(0xFFFFFFFF);
  static const _bottomMarginAboveSafeArea = 28.0;
  static const _minBottomMargin = 32.0;
  static const _fadeHeight = 180.0;
  static const _videoOverlapBehindPanel = 56.0;
  static const _channelSwitchTaps = 5;

  late final VideoPlayerController _controller;
  late bool _backgrounded;
  bool _initialized = false;
  bool _disposed = false;
  int _logoTaps = 0;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    _backgrounded =
        binding.lifecycleState == AppLifecycleState.paused ||
        binding.lifecycleState == AppLifecycleState.hidden;
    binding.addObserver(this);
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
      if (!mounted || _disposed) return;
      await _controller.setVolume(0);
      if (!mounted || _disposed) return;
      setState(() => _initialized = true);
      if (!_backgrounded) await _controller.play();
    } catch (_) {
      // Keep the white fallback surface if video initialization fails.
      if (mounted && !_disposed && _initialized) {
        setState(() => _initialized = false);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _backgrounded = false;
      if (_initialized && !_disposed) unawaited(_controller.play());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgrounded = true;
      if (_initialized && !_disposed && _controller.value.isPlaying) {
        unawaited(_controller.pause());
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller.dispose());
    super.dispose();
  }

  void _onLogoTap() {
    _logoTaps++;
    if (_logoTaps < _channelSwitchTaps) return;
    _logoTaps = 0;
    unawaited(_openChannelSwitchDialog());
  }

  Future<void> _openChannelSwitchDialog() async {
    final password = await showV5Dialog<String>(
      context,
      barrierDismissible: true,
      builder: (_) => const _ChannelPasswordDialog(),
    );
    if (password == null) return;
    final validate = widget.passwordValidator ?? _isValidChannelPassword;
    if (!validate(password)) return;
    final channel = sl<ApiChannelRepository>().toggleChannel();
    if (!mounted) return;
    context.showToast(
      'current using ${channel.ziggleBaseUrl}',
      type: ToastType.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final videoSize = _controller.value.size;
    final effectiveSize =
        videoSize.width > 0 && videoSize.height > 0
            ? videoSize
            : _fallbackVideoSize;

    final padding = MediaQuery.paddingOf(context);
    final topPadding = padding.top;
    final bottomMargin = math.max(
      padding.bottom + _bottomMarginAboveSafeArea,
      _minBottomMargin,
    );
    // Logo (35) + gap (10) + tagline (24) + gap (28) + button (52) + top breathing (12).
    const panelContentHeight = 161.0;
    final solidPanelHeight = panelContentHeight + bottomMargin;
    // Extend the video behind the upper portion of the bottom white panel so
    // the ease-curve fade blends seamlessly with zero visible seam.
    final videoBottomInset = math.max(
      0.0,
      solidPanelHeight - _videoOverlapBehindPanel,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _white,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final fadeHeight = math.min(
              _fadeHeight,
              math.max(120.0, (constraints.maxHeight - solidPanelHeight) * 0.34),
            );
            final overlayHeight = solidPanelHeight + fadeHeight;
            final fadeRatio = fadeHeight / overlayHeight;
            return Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  bottom: videoBottomInset,
                  child: AnimatedOpacity(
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
                          colors: [Color(0x38000000), Color(0x00000000)],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: overlayHeight,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: const [
                            Color(0x00FFFFFF),
                            Color(0x0FFFFFFF),
                            Color(0x36FFFFFF),
                            Color(0x6EFFFFFF),
                            Color(0xA6FFFFFF),
                            Color(0xD6FFFFFF),
                            Color(0xF7FFFFFF),
                            _white,
                            _white,
                          ],
                          stops: [
                            0.0,
                            0.15 * fadeRatio,
                            0.30 * fadeRatio,
                            0.45 * fadeRatio,
                            0.60 * fadeRatio,
                            0.75 * fadeRatio,
                            0.90 * fadeRatio,
                            fadeRatio,
                            1.0,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20, 12, 20, bottomMargin),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: GestureDetector(
                            key: const ValueKey('v5_login_logo'),
                            behavior: HitTestBehavior.opaque,
                            onTap: _onLogoTap,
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
                        ),
                        const SizedBox(height: 10),
                        Text.rich(
                          context.t.promotion.ziggle(
                            red: (text) => TextSpan(text: text),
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
            );
          },
        ),
      ),
    );
  }
}

class _ChannelPasswordDialog extends StatefulWidget {
  const _ChannelPasswordDialog();

  @override
  State<_ChannelPasswordDialog> createState() => _ChannelPasswordDialogState();
}

class _ChannelPasswordDialogState extends State<_ChannelPasswordDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, _controller.text);

  @override
  Widget build(BuildContext context) {
    return V5DialogFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 20,
        children: [
          Text(
            'enter password',
            textAlign: TextAlign.center,
            style: V5.label16Semi,
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: V5.gray100,
              borderRadius: BorderRadius.circular(12),
            ),
            child: TextField(
              controller: _controller,
              obscureText: true,
              style: V5.body15,
              cursorColor: V5.orange500,
              decoration: const InputDecoration.collapsed(hintText: ''),
              onSubmitted: (_) => _submit(),
            ),
          ),
          V5Button(label: context.t.common.confirm, onPressed: _submit),
        ],
      ),
    );
  }
}
