import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:lottie/lottie.dart';
import 'package:ziggle/gen/assets.gen.dart';

import 'v5_lottie.dart';

/// Logo-style flame vector framed inside a square [size]×[size] box
/// with Figma's 7% vertical / 16.28% horizontal inset.
///
/// Plays `flame.lottie` once when [active] transitions `false -> true`, then
/// settles on the static `flame_on.svg`. Turning off cancels immediately.
class V5FlameIcon extends StatefulWidget {
  const V5FlameIcon({
    super.key,
    required this.active,
    required this.size,
    this.loadComposition,
  });

  final bool active;
  final double size;

  /// Overrides the shared asset loader for this icon.
  final Future<LottieComposition> Function()? loadComposition;

  /// `flame.lottie` frames the final flame silhouette at 44.96%×57.33% of its
  /// 432×432 canvas (leaving headroom for rising cinders), whereas the static
  /// icon occupies 67.44%×86.00% inside [size]×[size]. Scaling the Lottie by
  /// 1.5 aligns frame 42 pixel-for-pixel with `flame_on.svg`.
  static const lottieScale = 1.5;

  @override
  State<V5FlameIcon> createState() => _V5FlameIconState();
}

class _V5FlameIconState extends State<V5FlameIcon>
    with SingleTickerProviderStateMixin {
  static LottieComposition? _cached;
  static Future<LottieComposition>? _loading;

  late final AnimationController _controller = AnimationController(vsync: this)
    ..addStatusListener(_onStatus);

  LottieComposition? _composition;
  bool _activationRequested = false;

  @override
  void initState() {
    super.initState();
    if (widget.loadComposition == null) _composition = _cached;
    if (_composition == null) {
      unawaited(_warmUp());
    }
  }

  Future<void> _warmUp() async {
    try {
      final composition =
          await (widget.loadComposition?.call() ?? (_loading ??= _loadAsset()));
      if (!mounted) return;
      setState(() {
        _composition = composition;
        if (_activationRequested) _play(composition);
      });
    } catch (_) {
      // Keep the static SVG if the animation cannot be loaded.
    }
  }

  static Future<LottieComposition> _loadAsset() async {
    try {
      return _cached = await AssetLottie(
        Assets.lotties.flame,
        decoder: decodeDotLottie,
      ).load();
    } finally {
      _loading = null;
    }
  }

  void _play(LottieComposition composition) {
    _controller.duration = composition.duration;
    _controller.forward(from: 0);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed &&
        _activationRequested &&
        mounted) {
      setState(() => _activationRequested = false);
    }
  }

  @override
  void didUpdateWidget(covariant V5FlameIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) {
      _activationRequested = true;
      if (_composition case final composition?) _play(composition);
    } else if (oldWidget.active && !widget.active) {
      _activationRequested = false;
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final composition = _composition;
    return SizedBox.square(
      dimension: size,
      child: _activationRequested && composition != null
          ? OverflowBox(
              maxWidth: size * V5FlameIcon.lottieScale,
              maxHeight: size * V5FlameIcon.lottieScale,
              child: SizedBox.square(
                dimension: size * V5FlameIcon.lottieScale,
                child: Lottie(
                  composition: composition,
                  controller: _controller,
                  fit: BoxFit.contain,
                ),
              ),
            )
          : Padding(
              padding: EdgeInsets.symmetric(
                horizontal: size * 0.1628,
                vertical: size * 0.07,
              ),
              child:
                  (widget.active
                          ? Assets.icons.v5.flameOn
                          : Assets.icons.v5.flameOff)
                      .svg(fit: BoxFit.contain),
            ),
    );
  }
}
