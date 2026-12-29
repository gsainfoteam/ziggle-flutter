import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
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

class _V5FeedPageState extends State<V5FeedPage> {
  static const _topBarHeight = 50.0;

  final _feedController = ScrollController();
  final _pinnedBorder = ValueNotifier<bool>(false);
  final _chipBarKey = GlobalKey<_CategoryChipBarState>();

  @override
  void initState() {
    super.initState();
    _feedController.addListener(_syncPinnedBorder);
  }

  void _syncPinnedBorder() {
    final pinned =
        _feedController.hasClients && _feedController.offset >= _topBarHeight;
    if (_pinnedBorder.value != pinned) {
      _pinnedBorder.value = pinned;
    }
  }

  @override
  void dispose() {
    _feedController.removeListener(_syncPinnedBorder);
    _feedController.dispose();
    _pinnedBorder.dispose();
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
    final headerHeight = bandHeight + 14.0;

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
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 50,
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
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _CategoryHeaderDelegate(
                  height: headerHeight,
                  showBorder: _pinnedBorder,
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
                ? V5SurveyBannerSlot(occludedTop: headerHeight)
                : null,
          ),
        ),
      ),
    );
  }
}

class _CategoryHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _CategoryHeaderDelegate({
    required this.height,
    required this.showBorder,
    required this.child,
  });

  final double height;
  final ValueListenable<bool> showBorder;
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
      builder: (_, bordered, content) => DecoratedBox(
        decoration: BoxDecoration(
          color: V5.gray50,
          border: bordered || overlapsContent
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
          if (_canScrollLeft) ...[
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: _fadeWidth,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerRight,
                      end: Alignment.centerLeft,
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
              left: 0,
              top: 0,
              bottom: 0,
              child: _ScrollArrowButton(
                label: labels.a11y.scrollCategoriesLeft,
                flip: true,
                onTap: () => _scrollTo(0),
              ),
            ),
          ],
          if (_canScrollRight) ...[
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: _fadeWidth,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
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
              right: 0,
              top: 0,
              bottom: 0,
              child: _ScrollArrowButton(
                label: labels.a11y.scrollCategoriesRight,
                flip: false,
                onTap: () => _scrollTo(
                  _scrollController.hasClients
                      ? _scrollController.position.maxScrollExtent
                      : 0,
                ),
              ),
            ),
          ],
        ],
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
    required this.onTap,
  });

  final String label;
  final bool flip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Widget icon = Assets.icons.v5.accountChevron.svg(width: 18, height: 18);
    if (flip) {
      icon = Transform.flip(flipX: true, child: icon);
    }
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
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
      ),
    );
  }
}
