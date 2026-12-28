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
    final urgent = !remaining.isNegative && days <= 3;
    final label = remaining.isNegative
        ? context.t.notice.dDay.overdue
        : days == 0
        ? 'D-Day'
        : 'D - $days';
    return Container(
      width: 55,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        color: urgent ? V5.orange50 : null,
        border: urgent ? null : Border.all(color: V5.gray200),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: TextStyle(
            color: urgent ? V5.orange500 : V5.gray600,
            fontFamily: FontFamily.bithumbGothic,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}
