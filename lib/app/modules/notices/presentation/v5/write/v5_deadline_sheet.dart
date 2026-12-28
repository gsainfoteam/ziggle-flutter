import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/date_time.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/gen/strings.g.dart';

import 'v5_write_widgets.dart';

/// Returns a future minute-aligned default deadline (1 hour ahead) so
/// confirming the picker's default value never saves an already-expired time.
DateTime _defaultFutureDeadline(DateTime now) {
  final target = now.toLocal().add(const Duration(hours: 1));
  return DateTime(
    target.year,
    target.month,
    target.day,
    target.hour,
    target.minute,
  );
}

Future<DateTime?> showV5DeadlineSheet(
  BuildContext context, {
  DateTime? initial,
  bool isEdit = false,
}) async {
  AnalyticsRepository.view(
    isEdit
        ? const AnalyticsEvent.noticeEditChangeDeadline()
        : const AnalyticsEvent.writeConfigSetDeadline(),
  );
  final defaultInitial = _defaultFutureDeadline(DateTime.now());
  final result = await showV5Sheet<DateTime>(
    context,
    child: _DeadlinePicker(initial: (initial ?? defaultInitial).toLocal()),
  );
  AnalyticsRepository.click(
    isEdit
        ? result == null
              ? const AnalyticsEvent.noticeEditSetDeadlineCancel()
              : const AnalyticsEvent.noticeEditSetDeadline()
        : result == null
        ? const AnalyticsEvent.writeConfigSetDeadlineCancel()
        : const AnalyticsEvent.writeConfigSetDeadline(),
  );
  return result;
}

class _DeadlinePicker extends StatefulWidget {
  const _DeadlinePicker({required this.initial});
  final DateTime initial;
  @override
  State<_DeadlinePicker> createState() => _DeadlinePickerState();
}

class _DeadlinePickerState extends State<_DeadlinePicker> {
  // Index calendar days in UTC so a daylight-saving transition cannot skip a day.
  static final _epoch = DateTime.utc(1);
  late final _initial = widget.initial;
  late int _day = DateTime.utc(
    _initial.year,
    _initial.month,
    _initial.day,
  ).difference(_epoch).inDays;
  late int _hour = (_initial.hour + 11) % 12;
  late int _minute = _initial.minute;
  late int _period = _initial.hour ~/ 12;

  DateTime _date(int index) => _epoch.add(Duration(days: index));

  void _confirm() {
    final date = _date(_day);
    Navigator.pop(
      context,
      DateTime(
        date.year,
        date.month,
        date.day,
        (_hour + 1) % 12 + 12 * _period,
        _minute,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = context.t.v5.compose;
    final locale = Localizations.localeOf(context);
    final format = DateFormat(
      locale.languageCode == 'ko' ? 'M월 d일 (E)' : 'MMM d (E)',
      locale.toString(),
    );
    final today = DateTime.now();
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 16,
      children: [
        V5SheetHeader(title: text.changeDue),
        SizedBox(
          height: 200,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                height: 40,
                decoration: BoxDecoration(
                  color: V5.gray100,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: _Wheel(
                      initial: _day,
                      onChange: (v) => _day = v,
                      label: (v) {
                        final day = _date(v);
                        return today.isSameDate(day)
                            ? text.today
                            : format.format(day);
                      },
                    ),
                  ),
                  _Wheel(
                    initial: _hour,
                    count: 12,
                    label: (v) => '${v + 1}',
                    onChange: (v) => _hour = v,
                  ),
                  _Wheel(
                    initial: _minute,
                    count: 60,
                    label: (v) => v.toString().padLeft(2, '0'),
                    onChange: (v) => _minute = v,
                  ),
                  _Wheel(
                    initial: _period,
                    count: 2,
                    label: (v) => DateFormat(
                      'a',
                      locale.toString(),
                    ).format(DateTime(2024, 1, 1, 12 * v)),
                    onChange: (v) => _period = v,
                  ),
                ],
              ),
            ],
          ),
        ),
        V5SheetActions(
          label: context.t.notice.write.link.change,
          onConfirm: _confirm,
        ),
      ],
    );
  }
}

class _Wheel extends StatefulWidget {
  const _Wheel({
    required this.initial,
    this.count,
    required this.label,
    required this.onChange,
  });
  final int initial;
  final int? count;
  final String Function(int index) label;
  final ValueChanged<int> onChange;
  @override
  State<_Wheel> createState() => _WheelState();
}

class _WheelState extends State<_Wheel> {
  late int _selected = widget.initial;
  late final _controller = FixedExtentScrollController(initialItem: _selected);
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final date = widget.count == null;
    return SizedBox(
      width: widget.count == 2 ? 76 : 50,
      // Use CupertinoPicker's underlying wheel without its fixed opacity.
      child: ListWheelScrollView.useDelegate(
        controller: _controller,
        physics: const FixedExtentScrollPhysics(),
        itemExtent: 40,
        diameterRatio: 100,
        squeeze: 1,
        onSelectedItemChanged: (v) {
          setState(() => _selected = v);
          widget.onChange(v);
        },
        childDelegate: ListWheelChildBuilderDelegate(
          childCount: widget.count,
          builder: (context, i) {
            final distance = (i - _selected).abs();
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _controller.animateToItem(
                i,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
              ),
              child: Align(
                alignment: date ? Alignment.centerRight : Alignment.center,
                child: Padding(
                  padding: EdgeInsets.only(right: date ? 10 : 0),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      widget.label(i),
                      style: distance == 0
                          ? V5.label16Semi
                          : V5.body15.copyWith(
                              color: distance == 1 ? V5.gray400 : V5.gray300,
                            ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
