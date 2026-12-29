import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/gen/fonts.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

class V5DeadlineChip extends StatefulWidget {
  const V5DeadlineChip(
    this.deadline, {
    super.key,
    @visibleForTesting this.now,
  });

  final DateTime deadline;
  final DateTime Function()? now;

  @override
  State<V5DeadlineChip> createState() => _V5DeadlineChipState();
}

class _V5DeadlineChipState extends State<V5DeadlineChip> {
  Timer? _timer;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _scheduleNextUpdate();
  }

  @override
  void didUpdateWidget(V5DeadlineChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deadline != widget.deadline || oldWidget.now != widget.now) {
      _scheduleNextUpdate();
    }
  }

  void _scheduleNextUpdate() {
    _timer?.cancel();
    _timer = null;
    final remaining = widget.deadline.difference(_now());
    if (remaining.isNegative) return;
    final days = remaining.inDays;
    final delay = days > 0
        ? remaining - Duration(days: days) + const Duration(milliseconds: 1)
        : remaining + const Duration(milliseconds: 1);
    _timer = Timer(delay, () {
      if (!mounted) return;
      setState(_scheduleNextUpdate);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final remaining = widget.deadline.difference(_now());
    final days = remaining.inDays;
    final state = remaining.isNegative
        ? _DeadlineState.closed
        : days == 0
        ? _DeadlineState.today
        : _DeadlineState.remaining;
    final label = switch (state) {
      _DeadlineState.remaining => 'D - $days',
      _DeadlineState.today => 'D-Day',
      _DeadlineState.closed => context.t.v5.deadlineClosed,
    };
    final style = switch (state) {
      _DeadlineState.remaining => const TextStyle(
        color: V5.orange500,
        fontFamily: FontFamily.bithumbGothic,
        fontWeight: FontWeight.w700,
        fontSize: 12,
      ),
      _DeadlineState.today => V5.chip12.copyWith(
        color: V5.orange500,
        letterSpacing: 0,
      ),
      _DeadlineState.closed => V5.chip12.copyWith(
        color: V5.gray600,
        letterSpacing: 0,
      ),
    };
    return Container(
      width: 55,
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 3),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        color: state == _DeadlineState.closed ? V5.white : V5.orange50,
        border: state == _DeadlineState.closed
            ? Border.all(color: V5.gray200)
            : null,
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label, style: style),
      ),
    );
  }
}

enum _DeadlineState { remaining, today, closed }
