import 'package:collection/collection.dart';
import 'package:flutter/cupertino.dart';
import 'package:lottie/lottie.dart';
import 'package:ziggle/gen/assets.gen.dart';

import 'v5_haptics.dart';

/// Decodes dotLottie v2 (`a/*.json`) and v1 (`animations/*.json`) archives
/// using the bundled `lottie` package without adding another dependency.
Future<LottieComposition?> decodeDotLottie(List<int> bytes) =>
    LottieComposition.decodeZip(
      bytes,
      filePicker: (files) => files.firstWhereOrNull(
        (file) =>
            (file.name.startsWith('a/') ||
                file.name.startsWith('animations/')) &&
            file.name.endsWith('.json'),
      ),
    );

class V5LoadingIndicator extends StatelessWidget {
  const V5LoadingIndicator({super.key, this.size = 40, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    Widget child = Lottie.asset(
      Assets.lotties.match,
      decoder: decodeDotLottie,
      repeat: true,
      fit: BoxFit.contain,
    );
    if (color case final tint?) {
      child = ColorFiltered(
        colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
        child: child,
      );
    }
    return SizedBox.square(dimension: size, child: child);
  }
}

/// Pull-to-refresh sliver displaying `match.lottie` and firing a single
/// [V5Haptics.refresh] tick when crossing the armed pull threshold.
class V5SliverRefreshControl extends StatefulWidget {
  const V5SliverRefreshControl({
    super.key,
    required this.onRefresh,
    this.indicatorSize = 36,
  });

  final Future<void> Function() onRefresh;
  final double indicatorSize;

  @override
  State<V5SliverRefreshControl> createState() => _V5SliverRefreshControlState();
}

class _V5SliverRefreshControlState extends State<V5SliverRefreshControl> {
  RefreshIndicatorMode _lastMode = RefreshIndicatorMode.inactive;

  Widget _buildIndicator(
    BuildContext context,
    RefreshIndicatorMode refreshState,
    double pulledExtent,
    double refreshTriggerPullDistance,
    double refreshIndicatorExtent,
  ) {
    if (refreshState == RefreshIndicatorMode.armed &&
        _lastMode != RefreshIndicatorMode.armed) {
      V5Haptics.refresh();
    }
    _lastMode = refreshState;

    if (refreshState == RefreshIndicatorMode.inactive || pulledExtent <= 0) {
      return const SizedBox.shrink();
    }
    final progress = (pulledExtent / refreshTriggerPullDistance).clamp(
      0.0,
      1.0,
    );
    final active =
        refreshState == RefreshIndicatorMode.armed ||
        refreshState == RefreshIndicatorMode.refresh;
    final opacity = refreshState == RefreshIndicatorMode.done
        ? (pulledExtent / refreshIndicatorExtent).clamp(0.0, 1.0)
        : active
        ? 1.0
        : progress;
    final scale = active ? 1.0 : 0.65 + 0.35 * progress;
    return Center(
      child: Opacity(
        opacity: opacity,
        child: Transform.scale(
          scale: scale,
          child: V5LoadingIndicator(size: widget.indicatorSize),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => CupertinoSliverRefreshControl(
    refreshTriggerPullDistance: 96,
    refreshIndicatorExtent: 56,
    builder: _buildIndicator,
    onRefresh: widget.onRefresh,
  );
}
