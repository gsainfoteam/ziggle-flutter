import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:ziggle/gen/strings.g.dart';

String v5TimeAgo(BuildContext context, DateTime createdAt, {DateTime? now}) =>
    v5TimeAgoWith(context.t, createdAt, now: now);

String v5TimeAgoWith(Translations t, DateTime createdAt, {DateTime? now}) {
  final raw = (now ?? DateTime.now()).difference(createdAt);
  final diff = raw.isNegative ? Duration.zero : raw;
  final days = diff.inDays;

  if (days >= 365) {
    return t.v5.timeAgo.yearsAgo(n: days ~/ 365);
  }
  if (days >= 30) {
    return t.v5.timeAgo.monthsAgo(n: min(11, days ~/ 30));
  }
  if (days >= 7) {
    return t.notice.calendar.weeksAgo(n: days ~/ 7);
  }
  if (days >= 1) {
    return t.notice.calendar.daysAgo(n: days);
  }
  if (diff.inHours > 0) {
    return t.notice.calendar.hoursAgo(n: diff.inHours);
  }
  if (diff.inMinutes > 0) {
    return t.notice.calendar.minutesAgo(n: diff.inMinutes);
  }
  return t.notice.calendar.secondsAgo(n: diff.inSeconds);
}
