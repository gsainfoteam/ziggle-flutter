import 'dart:math';

import 'package:flutter/widgets.dart';

import 'v5_style.dart';

/// Lightweight shimmer host sweeping gray/100 <-> gray/200 over 1.2s.
class V5Shimmer extends StatefulWidget {
  const V5Shimmer({super.key, required this.child, this.animate = true});

  final Widget child;
  final bool animate;

  @override
  State<V5Shimmer> createState() => _V5ShimmerState();
}

class _V5ShimmerState extends State<V5Shimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant V5Shimmer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate == oldWidget.animate) return;
    if (widget.animate) {
      _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _V5ShimmerScope(
    progress: _controller,
    animate: widget.animate,
    child: widget.child,
  );
}

class _V5ShimmerScope extends InheritedNotifier<Animation<double>> {
  const _V5ShimmerScope({
    required Animation<double> progress,
    required this.animate,
    required super.child,
  }) : super(notifier: progress);

  final bool animate;

  static _V5ShimmerScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_V5ShimmerScope>();
}

class V5SkeletonBox extends StatelessWidget {
  const V5SkeletonBox({
    super.key,
    this.width,
    this.height,
    this.radius = 6,
    this.animate = true,
  });

  final double? width;
  final double? height;
  final double radius;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final scope = _V5ShimmerScope.maybeOf(context);
    if (scope == null) {
      if (!animate) return _box(null);
      return V5Shimmer(
        child: Builder(
          builder: (context) => _box(_V5ShimmerScope.maybeOf(context)),
        ),
      );
    }
    return _box(scope);
  }

  Widget _box(_V5ShimmerScope? scope) {
    final value = scope != null && scope.animate
        ? (scope.notifier?.value ?? 0.0)
        : null;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: value == null ? V5.gray100 : null,
        gradient: value == null
            ? null
            : LinearGradient(
                begin: Alignment(-1.8 + value * 3.6, 0),
                end: Alignment(-0.2 + value * 3.6, 0),
                colors: const [V5.gray100, V5.gray200, V5.gray100],
              ),
      ),
    );
  }
}

class V5FeedSkeleton extends StatelessWidget {
  const V5FeedSkeleton({
    super.key,
    this.bookmarks = false,
    this.topPadding,
    this.shrinkWrap = false,
  });

  final bool bookmarks;
  final double? topPadding;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) => V5Shimmer(
    child: ListView.separated(
      shrinkWrap: shrinkWrap,
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        topPadding ?? (bookmarks ? 8 : 0),
        16,
        MediaQuery.paddingOf(context).bottom + 12,
      ),
      itemCount: 4,
      separatorBuilder: (_, _) => SizedBox(height: bookmarks ? 12 : 8),
      itemBuilder: (_, index) => _FeedCardSkeleton(withPhotos: index == 2),
    ),
  );
}

class _FeedCardSkeleton extends StatelessWidget {
  const _FeedCardSkeleton({required this.withPhotos});

  final bool withPhotos;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: V5.card,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            spacing: 8,
            children: [
              const V5SkeletonBox(width: 39, height: 24, radius: 7),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 84),
                    child: const V5SkeletonBox(
                      width: double.infinity,
                      height: 16,
                      radius: 5,
                    ),
                  ),
                ),
              ),
              const V5SkeletonBox(width: 55, height: 24, radius: 5),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              const V5SkeletonBox(width: double.infinity, height: 20, radius: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 196),
                child: const V5SkeletonBox(
                  width: double.infinity,
                  height: 20,
                  radius: 6,
                ),
              ),
            ],
          ),
          if (withPhotos)
            LayoutBuilder(
              builder: (_, constraints) {
                final size = max(
                  0.0,
                  min(105.0, (constraints.maxWidth - 14) / 3),
                );
                return Row(
                  spacing: 7,
                  children: [
                    V5SkeletonBox(width: size, height: size, radius: 10),
                    V5SkeletonBox(width: size, height: size, radius: 10),
                    V5SkeletonBox(width: size, height: size, radius: 10),
                  ],
                );
              },
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 7,
              children: [
                const V5SkeletonBox(width: double.infinity, height: 14, radius: 4),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 236),
                  child: const V5SkeletonBox(
                    width: double.infinity,
                    height: 14,
                    radius: 4,
                  ),
                ),
              ],
            ),
          const Row(
            children: [
              V5SkeletonBox(width: 52, height: 28, radius: 6),
              Spacer(),
              V5SkeletonBox(width: 24, height: 24, radius: 6),
              SizedBox(width: 12),
              V5SkeletonBox(width: 24, height: 24, radius: 6),
            ],
          ),
        ],
      ),
    ),
  );
}

class V5SearchSkeleton extends StatelessWidget {
  const V5SearchSkeleton({super.key});

  @override
  Widget build(BuildContext context) => V5Shimmer(
    child: ListView.builder(
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 4),
      itemCount: 6,
      itemBuilder: (_, index) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: V5.gray200)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Row(
              spacing: 8,
              children: [
                const V5SkeletonBox(width: 39, height: 24, radius: 7),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 120),
                      child: const V5SkeletonBox(
                        width: double.infinity,
                        height: 14,
                        radius: 4,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            FractionallySizedBox(
              widthFactor: index.isEven ? 0.78 : 0.62,
              child: const V5SkeletonBox(height: 18, radius: 5),
            ),
          ],
        ),
      ),
    ),
  );
}

class V5DetailBodySkeleton extends StatelessWidget {
  const V5DetailBodySkeleton({super.key, this.animate = true});

  final bool animate;

  @override
  Widget build(BuildContext context) => V5Shimmer(
    animate: animate,
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        V5SkeletonBox(height: 18, radius: 5),
        FractionallySizedBox(
          widthFactor: 0.92,
          child: V5SkeletonBox(height: 18, radius: 5),
        ),
        FractionallySizedBox(
          widthFactor: 0.96,
          child: V5SkeletonBox(height: 18, radius: 5),
        ),
        FractionallySizedBox(
          widthFactor: 0.68,
          child: V5SkeletonBox(height: 18, radius: 5),
        ),
        SizedBox(height: 6),
        V5SkeletonBox(height: 18, radius: 5),
        FractionallySizedBox(
          widthFactor: 0.84,
          child: V5SkeletonBox(height: 18, radius: 5),
        ),
      ],
    ),
  );
}

/// Image loader that shows a shimmering [V5SkeletonBox] while decoding/fetching
/// and crossfades smoothly into the loaded image over 250ms.
class V5SkeletonImage extends StatelessWidget {
  const V5SkeletonImage({
    super.key,
    required this.image,
    required this.fit,
    this.width,
    this.height,
    this.radius = 6,
    this.placeholderAspectRatio,
    this.errorBuilder,
  });

  static const fadeDuration = Duration(milliseconds: 250);

  final ImageProvider image;
  final BoxFit fit;
  final double? width;
  final double? height;
  final double radius;
  final double? placeholderAspectRatio;
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  Widget build(BuildContext context) => Image(
    image: image,
    width: width,
    height: height,
    fit: fit,
    errorBuilder: errorBuilder,
    frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
      if (wasSynchronouslyLoaded) return child;
      final loaded = frame != null;
      final placeholder = placeholderAspectRatio != null
          ? AspectRatio(
              aspectRatio: placeholderAspectRatio!,
              child: V5SkeletonBox(radius: radius),
            )
          : V5SkeletonBox(width: width, height: height, radius: radius);
      final switcher = AnimatedSwitcher(
        duration: fadeDuration,
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        layoutBuilder: (currentChild, previousChildren) => Stack(
          alignment: placeholderAspectRatio != null
              ? Alignment.topCenter
              : Alignment.center,
          children: [...previousChildren, ?currentChild],
        ),
        child: loaded
            ? KeyedSubtree(key: const ValueKey('image'), child: child)
            : KeyedSubtree(key: const ValueKey('skeleton'), child: placeholder),
      );
      if (placeholderAspectRatio != null) {
        return AnimatedSize(
          duration: fadeDuration,
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: switcher,
        );
      }
      return switcher;
    },
  );
}
