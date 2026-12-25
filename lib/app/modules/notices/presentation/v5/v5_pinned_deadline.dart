import 'dart:async';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/sliver_pinned_box_adapter.dart';
import 'package:ziggle/gen/assets.gen.dart';

import 'v5_deadline_chip.dart';

class V5PinnedDeadline extends StatefulWidget {
  const V5PinnedDeadline({
    super.key,
    required this.deadline,
    required this.controller,
  });
  final DateTime deadline;
  final ScrollController controller;

  @override
  State<V5PinnedDeadline> createState() => _V5PinnedDeadlineState();
}

class _V5PinnedDeadlineState extends State<V5PinnedDeadline> {
  Timer? _timer;
  bool _scrolled = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
    _schedule();
  }

  @override
  void didUpdateWidget(V5PinnedDeadline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onScroll);
      widget.controller.addListener(_onScroll);
    }
    if (oldWidget.deadline != widget.deadline) _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    final remaining = widget.deadline.difference(DateTime.now());
    if (remaining.isNegative) return;
    // The chip uses whole days and stays active through the exact deadline.
    final untilBoundary = remaining - Duration(days: remaining.inDays);
    _timer = Timer(untilBoundary + const Duration(milliseconds: 1), () {
      setState(() {});
      _schedule();
    });
  }

  void _onScroll() {
    final scrolled = widget.controller.offset > 20;
    if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onScroll);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final expired = widget.deadline.isBefore(DateTime.now());
    final radius = BorderRadius.circular(_scrolled ? 30 : 12);
    return SliverPinnedBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        child: Center(
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 100),
                foregroundDecoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(color: V5.gray200),
                ),
                decoration: BoxDecoration(
                  borderRadius: radius,
                  color: _scrolled
                      ? const Color(0xccffffff)
                      : expired
                      ? V5.gray200
                      : V5.gray50,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: _scrolled
                        ? MainAxisSize.min
                        : MainAxisSize.max,
                    spacing: 8,
                    children: [
                      Assets.icons.v5.clock.svg(),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            DateFormat('yyyy.MM.dd. HH:mm')
                                .format(widget.deadline.toLocal()),
                            style: V5.title18.copyWith(
                              color: expired ? V5.gray600 : V5.gray900,
                            ),
                          ),
                        ),
                      ),
                      V5DeadlineChip(widget.deadline),
                    ],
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
