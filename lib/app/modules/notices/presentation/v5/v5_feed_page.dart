import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_haptics.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_survey_banner.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

import 'v5_feed_cubit.dart';
import 'v5_notice_list.dart';

@visibleForTesting
double v5ChipScrollTargetOffset({
  required double chipLeft,
  required double chipRight,
  required double currentOffset,
  required double viewportWidth,
  required double maxScrollExtent,
  double fadeWidth = 104.0,
}) {
  if (maxScrollExtent <= 0.5) return 0.0;
  final rightVisibleEdge = viewportWidth - fadeWidth;
  if (chipRight - currentOffset > rightVisibleEdge &&
      currentOffset < maxScrollExtent - 0.5) {
    final target = (chipRight - rightVisibleEdge).clamp(0.0, maxScrollExtent);
    if (target > 0.5 && chipLeft - target < fadeWidth) {
      return ((chipLeft + chipRight - viewportWidth) / 2).clamp(
        0.0,
        maxScrollExtent,
      );
    }
    return target;
  }
  if (chipLeft - currentOffset < fadeWidth && currentOffset > 0.5) {
    final target = (chipLeft - fadeWidth).clamp(0.0, maxScrollExtent);
    if (target < maxScrollExtent - 0.5 &&
        chipRight - target > rightVisibleEdge) {
      return ((chipLeft + chipRight - viewportWidth) / 2).clamp(
        0.0,
        maxScrollExtent,
      );
    }
    return target;
  }
  return currentOffset;
}

class V5FeedPage extends StatefulWidget {
  const V5FeedPage({super.key});

  @override
  State<V5FeedPage> createState() => _V5FeedPageState();
}

class _V5FeedPageState extends State<V5FeedPage>
    with TickerProviderStateMixin {
  static const _topBarHeight = 50.0;

  final _feedController = ScrollController();
  final _headerBorder = ValueNotifier<bool>(false);
  final _visibleHeaderHeight = ValueNotifier<double>(_topBarHeight + 58.0);
  final _chipBarKey = GlobalKey<_CategoryChipBarState>();
  double _lastShrinkOffset = 0.0;
  bool _borderSyncScheduled = false;

  @override
  void initState() {
    super.initState();
    _feedController.addListener(_syncHeaderBorder);
  }

  double _currentScrollOffset() =>
      _feedController.hasClients ? _feedController.offset : 0.0;

  void _syncHeaderBorder() {
    final show = _currentScrollOffset() > _lastShrinkOffset + 0.5;
    if (_headerBorder.value != show) {
      _headerBorder.value = show;
    }
  }

  void _onTopBarShrinkChanged(double shrinkOffset, double chipsHeaderHeight) {
    _lastShrinkOffset = shrinkOffset;
    final nextHeaderHeight =
        (_topBarHeight - shrinkOffset).clamp(0.0, _topBarHeight) +
        chipsHeaderHeight;
    // Publish the current frame's header inset immediately so post-frame
    // banner visibility checks registered earlier by scroll listeners read
    // this frame's inset rather than the previous frame's.
    if ((_visibleHeaderHeight.value - nextHeaderHeight).abs() > 0.5) {
      _visibleHeaderHeight.value = nextHeaderHeight;
    }
    final show = _currentScrollOffset() > _lastShrinkOffset + 0.5;
    if (_headerBorder.value == show || _borderSyncScheduled) return;
    _borderSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _borderSyncScheduled = false;
      if (mounted) _syncHeaderBorder();
    });
  }

  @override
  void dispose() {
    _feedController.removeListener(_syncHeaderBorder);
    _feedController.dispose();
    _headerBorder.dispose();
    _visibleHeaderHeight.dispose();
    super.dispose();
  }

  void _onSelectCategory(NoticeType next, NoticeType current) {
    if (next != current) {
      V5Haptics.selection();
      if (_feedController.hasClients && _feedController.offset > 0) {
        _feedController.jumpTo(0);
      }
    }
    context.read<V5FeedCubit>().select(next);
    _chipBarKey.currentState?.ensureVisible(next);
  }

  @override
  Widget build(BuildContext context) {
    final labels = context.t.v5;
    final category = context.select(
      (V5FeedCubit cubit) => cubit.state.category,
    );
    final scaledTextHeight = MediaQuery.textScalerOf(
      context,
    ).scale(18.0).ceilToDouble();
    final chipHeight = max(36.0, scaledTextHeight + 18.0);
    final bandHeight = max(44.0, chipHeight + 8.0);
    final chipsHeaderHeight = bandHeight + 14.0;

    final topBar = SizedBox(
      height: _topBarHeight,
      child: Padding(
        padding: const EdgeInsets.only(left: 16, right: 8),
        child: Row(
          children: [
            Assets.icons.v5.logo.svg(),
            const SizedBox(width: 8),
            Assets.icons.v5.zgl.svg(semanticsLabel: 'zgl'),
            const Spacer(),
            IconButton(
              tooltip: labels.search,
              constraints: const BoxConstraints.tightFor(
                width: 50,
                height: 50,
              ),
              icon: Assets.icons.v5.search.svg(),
              onPressed: () {
                AnalyticsRepository.click(
                  const AnalyticsEvent.search(PageSource.feed),
                );
                const SearchRoute().push(context);
              },
            ),
          ],
        ),
      ),
    );

    return ColoredBox(
      color: V5.gray50,
      child: SafeArea(
        bottom: false,
        child: BlocListener<V5FeedCubit, V5FeedState>(
          listenWhen: (previous, current) =>
              previous.category != current.category,
          listener: (_, state) {
            _chipBarKey.currentState?.ensureVisible(state.category);
          },
          child: V5NoticeList(
            tab: V5List.feed,
            controller: _feedController,
            headerSlivers: [
              SliverPersistentHeader(
                floating: true,
                delegate: _FloatingTopBarDelegate(
                  height: _topBarHeight,
                  vsync: this,
                  onShrinkChanged: (shrinkOffset) =>
                      _onTopBarShrinkChanged(shrinkOffset, chipsHeaderHeight),
                  child: topBar,
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _CategoryHeaderDelegate(
                  height: chipsHeaderHeight,
                  showBorder: _headerBorder,
                  hasScrolledUnder: () =>
                      _currentScrollOffset() > _lastShrinkOffset + 0.5,
                  child: _CategoryChipBar(
                    key: _chipBarKey,
                    category: category,
                    chipHeight: chipHeight,
                    bandHeight: bandHeight,
                    onSelect: (next) => _onSelectCategory(next, category),
                  ),
                ),
              ),
            ],
            header: category == NoticeType.all
                ? V5SurveyBannerSlot(
                    occludedTopListenable: _visibleHeaderHeight,
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

class _FloatingTopBarDelegate extends SliverPersistentHeaderDelegate {
  _FloatingTopBarDelegate({
    required this.height,
    required this.vsync,
    required this.onShrinkChanged,
    required this.child,
  });

  static final _snapConfig = FloatingHeaderSnapConfiguration(
    curve: Curves.easeOut,
    duration: const Duration(milliseconds: 200),
  );

  final double height;
  @override
  final TickerProvider vsync;
  final ValueChanged<double> onShrinkChanged;
  final Widget child;

  @override
  double get minExtent => 0;

  @override
  double get maxExtent => height;

  @override
  FloatingHeaderSnapConfiguration get snapConfiguration => _snapConfig;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final visibleHeight = (height - shrinkOffset).clamp(0.0, height);
    final hidden = visibleHeight <= 0.5;
    onShrinkChanged(shrinkOffset.clamp(0.0, height));
    if (hidden) return const SizedBox.shrink();
    return ColoredBox(
      color: V5.gray50,
      child: ClipRect(
        child: SizedBox(
          height: visibleHeight,
          child: OverflowBox(
            alignment: Alignment.bottomCenter,
            minHeight: height,
            maxHeight: height,
            child: child,
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _FloatingTopBarDelegate oldDelegate) =>
      height != oldDelegate.height ||
      vsync != oldDelegate.vsync ||
      child != oldDelegate.child;
}

class _CategoryHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _CategoryHeaderDelegate({
    required this.height,
    required this.showBorder,
    required this.hasScrolledUnder,
    required this.child,
  });

  final double height;
  final ValueListenable<bool> showBorder;
  final bool Function() hasScrolledUnder;
  final Widget child;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return ValueListenableBuilder<bool>(
      valueListenable: showBorder,
      builder: (_, _, content) => DecoratedBox(
        decoration: BoxDecoration(
          color: V5.gray50,
          border: hasScrolledUnder()
              ? const Border(bottom: BorderSide(color: V5.gray200))
              : null,
        ),
        child: content,
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 10),
        child: child,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _CategoryHeaderDelegate oldDelegate) =>
      height != oldDelegate.height ||
      showBorder != oldDelegate.showBorder ||
      child != oldDelegate.child;
}

class _CategoryChipBar extends StatefulWidget {
  const _CategoryChipBar({
    super.key,
    required this.category,
    required this.chipHeight,
    required this.bandHeight,
    required this.onSelect,
  });

  final NoticeType category;
  final double chipHeight;
  final double bandHeight;
  final ValueChanged<NoticeType> onSelect;

  @override
  State<_CategoryChipBar> createState() => _CategoryChipBarState();
}

class _CategoryChipBarState extends State<_CategoryChipBar> {
  static const _fadeWidth = 104.0;
  static const _scrollDuration = Duration(milliseconds: 280);
  static const _scrollCurve = Curves.easeOutCubic;
  static const _order = [
    NoticeType.all,
    NoticeType.academic,
    NoticeType.recruit,
    NoticeType.event,
    NoticeType.general,
    NoticeType.deadline,
  ];

  final _scrollController = ScrollController();
  final _viewportKey = GlobalKey();
  late final Map<NoticeType, GlobalKey> _chipKeys = {
    for (final type in _order) type: GlobalKey(),
  };

  bool _canScrollLeft = false;
  bool _canScrollRight = false;
  bool _metricsCheckScheduled = false;
  bool _ensureSelectedPending = false;
  double? _lastViewportWidth;
  double? _lastMaxScrollExtent;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_syncEdges);
    _scheduleMetricsSync(ensureSelected: widget.category != NoticeType.all);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleMetricsSync();
  }

  @override
  void didUpdateWidget(covariant _CategoryChipBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chipHeight != widget.chipHeight ||
        oldWidget.bandHeight != widget.bandHeight) {
      _scheduleMetricsSync();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_syncEdges);
    _scrollController.dispose();
    super.dispose();
  }

  void _scheduleMetricsSync({bool ensureSelected = false}) {
    _ensureSelectedPending = _ensureSelectedPending || ensureSelected;
    if (_metricsCheckScheduled) return;
    _metricsCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _metricsCheckScheduled = false;
      final shouldEnsure = _ensureSelectedPending;
      _ensureSelectedPending = false;
      if (!mounted) return;
      final dimensionsChanged = _syncEdges();
      if (shouldEnsure || dimensionsChanged) {
        ensureVisible(widget.category, animate: false);
      }
    });
  }

  bool _syncEdges() {
    if (!_scrollController.hasClients) return false;
    final position = _scrollController.position;
    if (!position.hasContentDimensions || !position.hasViewportDimension) {
      return false;
    }
    final viewport = position.viewportDimension;
    final maxExtent = position.maxScrollExtent;
    final changed =
        (_lastViewportWidth != null &&
            (viewport - _lastViewportWidth!).abs() > 0.5) ||
        (_lastMaxScrollExtent != null &&
            (maxExtent - _lastMaxScrollExtent!).abs() > 0.5);
    _lastViewportWidth = viewport;
    _lastMaxScrollExtent = maxExtent;

    final pixels = position.pixels;
    final left = maxExtent > 0.5 && pixels > 0.5;
    final right = maxExtent > 0.5 && pixels < maxExtent - 0.5;
    if (left != _canScrollLeft || right != _canScrollRight) {
      setState(() {
        _canScrollLeft = left;
        _canScrollRight = right;
      });
    }
    return changed;
  }

  void _scrollTo(double target, {bool animate = true}) {
    if (!_scrollController.hasClients) return;
    final clamped = target.clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    if ((clamped - _scrollController.offset).abs() < 0.5) return;
    if (animate) {
      _scrollController.animateTo(
        clamped,
        duration: _scrollDuration,
        curve: _scrollCurve,
      );
    } else {
      _scrollController.jumpTo(clamped);
    }
  }

  void ensureVisible(NoticeType type, {bool animate = true}) {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (!position.hasContentDimensions || !position.hasViewportDimension) {
      return;
    }
    final chipContext = _chipKeys[type]?.currentContext;
    final viewportContext = _viewportKey.currentContext;
    if (chipContext == null || viewportContext == null) return;
    final chipBox = chipContext.findRenderObject();
    final viewportBox = viewportContext.findRenderObject();
    if (chipBox is! RenderBox ||
        viewportBox is! RenderBox ||
        !chipBox.hasSize ||
        !viewportBox.hasSize) {
      return;
    }
    final chipOffsetInViewport = chipBox.localToGlobal(
      Offset.zero,
      ancestor: viewportBox,
    );
    final chipLeft = chipOffsetInViewport.dx + position.pixels;
    final chipRight = chipLeft + chipBox.size.width;
    final target = v5ChipScrollTargetOffset(
      chipLeft: chipLeft,
      chipRight: chipRight,
      currentOffset: position.pixels,
      viewportWidth: viewportBox.size.width,
      maxScrollExtent: position.maxScrollExtent,
      fadeWidth: _fadeWidth,
    );
    _scrollTo(target, animate: animate);
  }

  @override
  Widget build(BuildContext context) {
    final labels = context.t.v5;
    final tabs = {
      NoticeType.all: labels.all,
      NoticeType.academic: labels.academic,
      NoticeType.recruit: labels.recruit,
      NoticeType.event: labels.event,
      NoticeType.general: labels.general,
      NoticeType.deadline: labels.deadline,
    };
    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final selectedStyle = V5.button15.copyWith(
      color: V5.white,
      height: 18 / 15,
      letterSpacing: 0,
    );
    final unselectedStyle = V5.label15Semi.copyWith(
      color: V5.gray900,
      height: 18 / 15,
      letterSpacing: 0,
    );

    return SizedBox(
      key: _viewportKey,
      height: widget.bandHeight,
      child: Stack(
        children: [
          NotificationListener<ScrollMetricsNotification>(
            onNotification: (_) {
              _scheduleMetricsSync();
              return true;
            },
            child: SingleChildScrollView(
              controller: _scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              child: Row(
                spacing: 8,
                children: [
                  for (final entry in tabs.entries)
                    _CategoryChip(
                      key: _chipKeys[entry.key],
                      label: entry.value,
                      selected: widget.category == entry.key,
                      chipHeight: widget.chipHeight,
                      bandHeight: widget.bandHeight,
                      selectedStyle: selectedStyle,
                      unselectedStyle: unselectedStyle,
                      textDirection: textDirection,
                      textScaler: textScaler,
                      onTap: () => widget.onSelect(entry.key),
                    ),
                ],
              ),
            ),
          ),
          _CategoryScrollHint(
            visible: _canScrollLeft,
            isLeft: true,
            fadeWidth: _fadeWidth,
            label: labels.a11y.scrollCategoriesLeft,
            onTap: () => _scrollTo(0),
          ),
          _CategoryScrollHint(
            visible: _canScrollRight,
            isLeft: false,
            fadeWidth: _fadeWidth,
            label: labels.a11y.scrollCategoriesRight,
            onTap: () => _scrollTo(
              _scrollController.hasClients
                  ? _scrollController.position.maxScrollExtent
                  : 0,
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryScrollHint extends StatelessWidget {
  const _CategoryScrollHint({
    required this.visible,
    required this.isLeft,
    required this.fadeWidth,
    required this.label,
    required this.onTap,
  });

  static const _fadeDuration = Duration(milliseconds: 200);

  final bool visible;
  final bool isLeft;
  final double fadeWidth;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : _fadeDuration;

    return Positioned(
      left: isLeft ? 0 : null,
      right: isLeft ? null : 0,
      top: 0,
      bottom: 0,
      width: fadeWidth,
      child: ExcludeSemantics(
        excluding: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1.0 : 0.0,
          duration: duration,
          curve: Curves.easeOut,
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: isLeft
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        end: isLeft
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        stops: const [0.0, 0.6, 1.0],
                        colors: [
                          V5.gray50.withValues(alpha: 0),
                          V5.gray50,
                          V5.gray50,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: isLeft ? 0 : null,
                right: isLeft ? null : 0,
                top: 0,
                bottom: 0,
                child: IgnorePointer(
                  ignoring: !visible,
                  child: _ScrollArrowButton(
                    label: label,
                    flip: isLeft,
                    enabled: visible,
                    onTap: onTap,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    super.key,
    required this.label,
    required this.selected,
    required this.chipHeight,
    required this.bandHeight,
    required this.selectedStyle,
    required this.unselectedStyle,
    required this.textDirection,
    required this.textScaler,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final double chipHeight;
  final double bandHeight;
  final TextStyle selectedStyle;
  final TextStyle unselectedStyle;
  final TextDirection textDirection;
  final TextScaler textScaler;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: selectedStyle),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final fixedWidth = painter.width.ceilToDouble() + 30;
    painter.dispose();

    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: bandHeight,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: fixedWidth,
                minHeight: chipHeight,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: selected ? V5.gray900 : V5.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: selected ? V5.gray900 : V5.gray200,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      style: selected ? selectedStyle : unselectedStyle,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScrollArrowButton extends StatelessWidget {
  const _ScrollArrowButton({
    required this.label,
    required this.flip,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool flip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Widget icon = Assets.icons.v5.accountChevron.svg(width: 18, height: 18);
    if (flip) {
      icon = Transform.flip(flipX: true, child: icon);
    }
    final button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Center(
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: V5.white,
              shape: BoxShape.circle,
              border: Border.all(color: V5.gray200),
            ),
            child: Center(child: icon),
          ),
        ),
      ),
    );
    if (!enabled) return button;
    return Semantics(
      button: true,
      label: label,
      child: button,
    );
  }
}
