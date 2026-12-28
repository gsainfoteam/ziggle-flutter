import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/widgets.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_dialog.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

class V5EditTimer extends StatefulWidget {
  const V5EditTimer({
    super.key,
    required this.deadline,
    required this.onExpired,
  }) : builder = null;
  const V5EditTimer.menu({
    super.key,
    required this.deadline,
    required this.builder,
  }) : onExpired = null;
  final DateTime deadline;
  final VoidCallback? onExpired;
  final Widget Function(String? remaining)? builder;

  @override
  State<V5EditTimer> createState() => _V5EditTimerState();
}

class _V5EditTimerState extends State<V5EditTimer> {
  Timer? _timer;
  Duration get _remaining => widget.deadline.difference(DateTime.now());

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(V5EditTimer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.deadline != oldWidget.deadline) _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    if (_remaining.isNegative && widget.builder != null) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {});
      if (_remaining.isNegative) {
        timer.cancel();
        if (widget.onExpired != null) _expire();
      }
    });
  }

  Future<void> _expire() async {
    widget.onExpired!();
    FocusManager.instance.primaryFocus?.unfocus();
    final t = context.t.v5.compose;
    await V5Dialog(
      title: t.cannotEdit,
      description: t.expiredHint,
      confirmLabel: t.ok,
      alert: true,
    ).show(context);
    if (mounted) context.maybePop();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duration = _remaining;
    String two(int v) => v.toString().padLeft(2, '0');
    final remaining = duration.isNegative
        ? null
        : '${two(duration.inMinutes)}:${two(duration.inSeconds % 60)}';
    if (widget.builder != null) return widget.builder!(remaining);
    final t = context.t.v5.compose;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: remaining == null ? V5.gray100 : V5.orange50,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        spacing: 8,
        children: [
          (remaining == null
                  ? Assets.icons.v5.optionClock
                  : Assets.icons.v5.editTimer)
              .svg(),
          Expanded(
            child: Text(
              remaining == null ? t.expired : t.timeLabel,
              style: V5.label14,
            ),
          ),
          if (remaining != null)
            Text(
              remaining,
              style: V5.label16Semi.copyWith(color: V5.orange500),
            ),
        ],
      ),
    );
  }
}
