import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:auto_route/auto_route.dart';
import 'package:collection/collection.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/v5/ui_mode.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_dialog.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_button.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_pressable.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/core/domain/repositories/api_channel_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/auth_bloc.dart';
import 'package:ziggle/app/values/palette.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

bool _isValidPassword(String password) {
  final bytes = utf8.encode(password);
  final digest = sha1.convert(bytes).toString();
  return digest == 'bf782aa0b57c80e2b10b2f195327a32f60e250af';
}

@RoutePage()
class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const _Layout();
  }
}

class _Layout extends StatelessWidget {
  const _Layout();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _BoardAnimation(
              openHidden: () async {
                final text = TextEditingController();
                if (UiMode.useV5) {
                  await showV5Dialog<void>(
                    context,
                    barrierDismissible: true,
                    builder: (context) => V5DialogFrame(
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
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: V5.gray100,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: TextField(
                              controller: text,
                              obscureText: true,
                              style: V5.body15,
                              cursorColor: V5.orange500,
                              decoration: const InputDecoration.collapsed(
                                hintText: '',
                              ),
                              onSubmitted: (_) => Navigator.pop(context),
                            ),
                          ),
                          V5Button(
                            label: context.t.common.confirm,
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                    ),
                  );
                } else {
                  await showCupertinoDialog(
                    context: context,
                    barrierDismissible: true,
                    builder: (context) => CupertinoAlertDialog(
                      title: const Text('enter password'),
                      content: CupertinoTextField(controller: text),
                    ),
                  );
                }
                final password = text.text;
                text.dispose();
                if (!_isValidPassword(password)) return;
                final channel = sl<ApiChannelRepository>().toggleChannel();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('current using ${channel.ziggleBaseUrl}'),
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(8) + EdgeInsets.only(top: 40),
              child: Column(
                children: [
                  Assets.logo.long.svg(height: 50),
                  Text.rich(
                    context.t.promotion.ziggle(
                      red: (text) => TextSpan(
                        text: text,
                        style: const TextStyle(color: Palette.primary),
                      ),
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 50,
                    child: BlocBuilder<AuthBloc, AuthState>(
                      builder: (context, state) => Semantics(
                        identifier: 'login.button',
                        child: ZiggleButton.cta(
                          onPressed: () => context.read<AuthBloc>().add(
                            const AuthEvent.login(source: PageSource.login),
                          ),
                          loading: state.maybeWhen(
                            orElse: () => false,
                            loading: () => true,
                            // 로그인 후 프로필을 기다리는 동안에도 다시 누르지 못하게 한다.
                            authenticated: () => true,
                          ),
                          child: Text(context.t.user.account.login),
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
    );
  }
}

class _BoardAnimation extends StatelessWidget {
  final VoidCallback? openHidden;
  const _BoardAnimation({this.openHidden});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) =>
          _BoardAnimationLayout(constraints, openHidden),
    );
  }
}

class _BoardAnimationLayout extends StatefulWidget {
  final BoxConstraints constraints;
  final VoidCallback? openHidden;

  const _BoardAnimationLayout(this.constraints, this.openHidden);

  @override
  State<_BoardAnimationLayout> createState() => _BoardAnimationLayoutState();
}

class _BoardAnimationLayoutState extends State<_BoardAnimationLayout> {
  static const _kGap = 12.0;
  static const _kWidth = 160.0;

  late final Timer _timer;
  final _rects = <Rect>[];
  var speed = 10.0;
  final _clicks = <double>[];

  @override
  void initState() {
    super.initState();
    _period();
    _timer = Timer.periodic(const Duration(milliseconds: 10), _period);
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  void _period([_]) {
    setState(() {
      final maxHeight = widget.constraints.maxHeight;
      final maxWidth = widget.constraints.maxWidth;

      while (_rects.isEmpty || _rects.last.left > 0) {
        final lastLeft = _rects.isEmpty ? 0 : _rects.last.left;
        final left = lastLeft - _kWidth - _kGap;
        final right = left + _kWidth;

        final rects = <Rect>[];
        while (rects.isEmpty || rects.last.bottom < maxHeight) {
          final lastBottom = rects.isEmpty ? -30.0 : rects.last.bottom;
          final top = lastBottom + _kGap;
          final bottom = top + Random().nextDouble() * 100 + 100;
          rects.add(Rect.fromLTRB(left, lastBottom + _kGap, right, bottom));
        }
        rects.removeLast();
        _rects.addAll(rects);
      }

      if (_rects.first.right < maxWidth) {
        speed /= 0.95;
      } else if (speed > 0.2) {
        speed *= 0.95;
      }
      _rects.removeWhere((rect) => rect.left > maxWidth + _kWidth);
      for (var i = 0; i < _rects.length; i++) {
        final rect = _rects[i];
        _rects[i] = rect.translate(speed, 0);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: _rects
          .map((rect) => _Article(rect: rect, onTap: _checkHidden))
          .toList(),
    );
  }

  void _checkHidden(double opacity) {
    _clicks.add(opacity);
    final zip = IterableZip([
      _clicks.reversed.take(2),
      _clicks.reversed.skip(1).take(2),
    ]);
    final opacityCondition = zip.every(
      (element) => element.first - element.last > 0.1,
    );
    final countCondition = zip.length == 2;
    if (!opacityCondition || !countCondition) return;
    widget.openHidden?.call();
  }
}

class _Article extends StatelessWidget {
  final Rect rect;
  final void Function(double opacity)? onTap;

  const _Article({required this.rect, this.onTap});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final opacity = max(0.0, min((rect.left / width) / 2.5 + 0.5, 1.0));
    return Positioned.fromRect(
      rect: rect,
      child: ZigglePressable(
        onPressed: () => onTap?.call(opacity),
        child: Container(
          decoration: BoxDecoration(
            color: Palette.primary.withValues(alpha: opacity),
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      ),
    );
  }
}
