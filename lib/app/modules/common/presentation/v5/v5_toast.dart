import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:ziggle/gen/assets.gen.dart';

import 'v5_style.dart';

enum ToastType { error, success }

/// Marks a subtree where the floating [V5NavigationBar] is visible so [V5Toast]
/// positions itself above the tab bar instead of the home indicator.
class V5ToastTabBarScope extends InheritedWidget {
  const V5ToastTabBarScope({super.key, required super.child});

  static bool hasTabBar(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<V5ToastTabBarScope>() != null;

  @override
  bool updateShouldNotify(V5ToastTabBarScope oldWidget) => false;
}

/// Figma v5 Toast (110:2254): dark translucent pill (#303030 @ 94%),
/// 16×16 white leading icon, Pretendard Regular 13 white text that wraps only
/// when it does not fit one line, fade + slight upward slide over 2 seconds.
class V5Toast extends StatelessWidget {
  const V5Toast({
    super.key,
    required this.message,
    this.type = ToastType.error,
  });

  final String message;
  final ToastType type;

  static const backgroundColor = Color(0xF0303030);
  static const displayDuration = Duration(seconds: 2);
  static const _enterDuration = Duration(milliseconds: 200);
  static const _exitDuration = Duration(milliseconds: 180);
  static const _bottomGap = 12.0;
  static const _tabBarHeight = 64.0;

  static GlobalKey<NavigatorState>? rootNavigatorKey;
  static OverlayEntry? _activeEntry;

  static void dismiss() {
    final entry = _activeEntry;
    _activeEntry = null;
    entry?.remove();
    entry?.dispose();
  }

  static bool show(
    BuildContext context, {
    required String message,
    ToastType type = ToastType.error,
    Duration duration = displayDuration,
  }) {
    final overlay =
        Overlay.maybeOf(context, rootOverlay: true) ??
        rootNavigatorKey?.currentState?.overlay;
    if (overlay == null) return false;

    dismiss();

    final mq = MediaQuery.of(context);
    final hasTabBar = V5ToastTabBarScope.hasTabBar(context);
    final baseBottom = hasTabBar
        ? max(mq.padding.bottom, max(mq.viewPadding.bottom, 17.0) + _tabBarHeight)
        : mq.viewPadding.bottom;
    final bottomOffset = max(baseBottom, mq.viewInsets.bottom) + _bottomGap;

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _V5ToastOverlay(
        message: message,
        type: type,
        duration: duration,
        bottomOffset: bottomOffset,
        onDismissed: () {
          if (_activeEntry == entry) dismiss();
        },
      ),
    );
    overlay.insert(entry);
    _activeEntry = entry;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    const white = Color(0xFFFFFFFF);
    final icon = type == ToastType.success
        ? Assets.icons.v5.toastCheck
        : Assets.icons.v5.toastAlert;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 16, 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            icon.svg(
              width: 16,
              height: 16,
              colorFilter: const ColorFilter.mode(white, BlendMode.srcIn),
            ),
            Flexible(
              child: Text(
                message,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: V5.caption13.copyWith(
                  color: white,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _V5ToastOverlay extends StatefulWidget {
  const _V5ToastOverlay({
    required this.message,
    required this.type,
    required this.duration,
    required this.bottomOffset,
    required this.onDismissed,
  });

  final String message;
  final ToastType type;
  final Duration duration;
  final double bottomOffset;
  final VoidCallback onDismissed;

  @override
  State<_V5ToastOverlay> createState() => _V5ToastOverlayState();
}

class _V5ToastOverlayState extends State<_V5ToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: V5Toast._enterDuration,
    reverseDuration: V5Toast._exitDuration,
  );
  late final Animation<double> _opacity = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeIn,
  );
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, 0.25),
    end: Offset.zero,
  ).animate(_opacity);

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller.forward();
    _timer = Timer(widget.duration, _dismiss);
  }

  Future<void> _dismiss() async {
    if (!mounted) return;
    await _controller.reverse();
    if (mounted) widget.onDismissed();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Positioned(
    left: 16,
    right: 16,
    bottom: widget.bottomOffset,
    child: IgnorePointer(
      child: Center(
        child: FadeTransition(
          opacity: _opacity,
          child: SlideTransition(
            position: _slide,
            child: Semantics(
              container: true,
              liveRegion: true,
              child: V5Toast(message: widget.message, type: widget.type),
            ),
          ),
        ),
      ),
    ),
  );
}
