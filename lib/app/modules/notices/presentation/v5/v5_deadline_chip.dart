import 'package:flutter/widgets.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/gen/fonts.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

class V5DeadlineChip extends StatelessWidget {
  const V5DeadlineChip(this.deadline, {super.key});
  final DateTime deadline;

  @override
  Widget build(BuildContext context) {
    final remaining = deadline.difference(DateTime.now());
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
