import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_content_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

class V5AdditionalNotices extends StatelessWidget {
  const V5AdditionalNotices({
    super.key,
    required this.notice,
    required this.language,
  });
  final NoticeEntity notice;
  final Language language;

  @override
  Widget build(BuildContext context) {
    final entries = <int, NoticeContentEntity>{};
    for (final entry in notice.additionalContents) {
      if (entry.lang == language || !entries.containsKey(entry.id)) {
        entries[entry.id] = entry;
      }
    }
    var previous = notice.deadline;
    final cards = <Widget>[];
    for (final entry in entries.values) {
      cards.add(_Card(entry: entry, previous: previous));
      previous = entry.deadline ?? previous;
    }
    return SliverList.list(children: cards);
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.entry, required this.previous});
  final NoticeContentEntity entry;
  final DateTime? previous;

  @override
  Widget build(BuildContext context) {
    final labels = context.t.notice.additional;
    final date = DateFormat('yyyy.MM.dd HH:mm');
    final style = V5.label16.copyWith(color: V5.gray600);
    final deadline = entry.deadline;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        decoration: BoxDecoration(
          color: V5.gray100,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          spacing: 10,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(labels.title, style: V5.title20),
                Text(date.format(entry.createdAt.toLocal()), style: style),
              ],
            ),
            if (deadline != null && deadline != previous)
              DecoratedBox(
                decoration: V5.card,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(15, 13, 15, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 5,
                    children: [
                      Text(labels.deadline, style: style),
                      if (previous case final before?)
                        Row(
                          spacing: 5,
                          children: [
                            Flexible(
                              child: Text(
                                date.format(before.toLocal()),
                                style: style,
                              ),
                            ),
                            Assets.icons.v5.arrowRight.svg(),
                          ],
                        ),
                      Text(
                        date.format(deadline.toLocal()),
                        style: V5.label16Semi.copyWith(color: V5.orange500),
                      ),
                    ],
                  ),
                ),
              ),
            Text(entry.content, style: V5.body18.copyWith(color: V5.gray600)),
          ],
        ),
      ),
    );
  }
}
