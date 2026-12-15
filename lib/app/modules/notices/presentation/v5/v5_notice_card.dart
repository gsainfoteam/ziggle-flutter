import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/date_time.dart';
import 'package:ziggle/app/modules/common/presentation/utils/cover_resize_image.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/fonts.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

class V5NoticeCard extends StatelessWidget {
  const V5NoticeCard({
    super.key,
    required this.notice,
    required this.onOpen,
    required this.onLike,
    required this.onBookmark,
    required this.onShare,
  });

  final NoticeEntity notice;
  final VoidCallback onOpen;
  final VoidCallback onLike;
  final VoidCallback onBookmark;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final icons = Assets.icons.v5;
    final liked = notice.reacted(NoticeReaction.like);
    final images = notice.images;
    final id = 'notice.card.${notice.id}';
    return Semantics(
      identifier: id,
      child: GestureDetector(
        onTap: onOpen,
        behavior: HitTestBehavior.opaque,
        child: DecoratedBox(
          decoration: V5.card,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 24),
                  child: Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            icons.author.svg(),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                notice.group?.name ?? notice.author.name,
                                style: V5.label14.copyWith(color: V5.gray600),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              notice.createdAt.getTimeAgo(context),
                              style: V5.caption12.copyWith(color: V5.gray400),
                            ),
                          ],
                        ),
                      ),
                      if (notice.currentDeadline case final deadline?) ...[
                        const SizedBox(width: 8),
                        _Deadline(deadline),
                      ],
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: images.isEmpty ? 6 : 12,
                  children: [
                    Text(
                      notice.titles.current,
                      style: V5.title18,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (images.isEmpty)
                      Text(
                        notice.contents.current,
                        style: V5.caption12.copyWith(color: V5.gray400),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      )
                    else
                      _Thumbnails(images),
                  ],
                ),
                Row(
                  children: [
                    Semantics(
                      identifier: '$id.like',
                      button: true,
                      label: context.t.v5.fire,
                      selected: liked,
                      child: GestureDetector(
                        onTap: onLike,
                        behavior: HitTestBehavior.opaque,
                        child: Row(
                          spacing: 4,
                          children: [
                            SizedBox(
                              width: 20,
                              height: 24,
                              child: Center(
                                child: (liked ? icons.fire : icons.fireEmpty)
                                    .svg(),
                              ),
                            ),
                            Text(
                              '${notice.likes}',
                              style: const TextStyle(
                                fontFamily: FontFamily.bithumbGothic,
                                fontWeight: FontWeight.w700,
                                fontStyle: FontStyle.italic,
                                fontSize: 16,
                                color: V5.gray900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    Semantics(
                      identifier: '$id.bookmark',
                      button: true,
                      label: context.t.v5.bookmarks,
                      selected: notice.isBookmarked,
                      child: GestureDetector(
                        onTap: onBookmark,
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child:
                              (notice.isBookmarked
                                      ? icons.bookmark
                                      : icons.bookmarkEmpty)
                                  .svg(),
                        ),
                      ),
                    ),
                    Semantics(
                      identifier: '$id.share',
                      button: true,
                      label: context.t.v5.share,
                      child: GestureDetector(
                        onTap: onShare,
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(6, 2, 0, 2),
                          child: icons.share.svg(),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Thumbnails extends StatelessWidget {
  const _Thumbnails(this.images);
  final List<ImageProvider> images;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = min(100.0, (constraints.maxWidth - 8) / 3);
        final pixels = (size * MediaQuery.devicePixelRatioOf(context)).ceil();
        const radius = BorderRadius.all(Radius.circular(4));
        return Row(
          spacing: 4,
          children: [
            for (final image in images.take(3))
              DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: const BoxDecoration(
                  border: Border.fromBorderSide(BorderSide(color: V5.gray200)),
                  borderRadius: radius,
                ),
                child: ClipRRect(
                  borderRadius: radius,
                  child: Image(
                    width: size,
                    height: size,
                    fit: BoxFit.cover,
                    image: CoverResizeImage(
                      image,
                      width: pixels,
                      height: pixels,
                    ),
                    errorBuilder: (_, _, _) => SizedBox.square(
                      dimension: size,
                      child: const ColoredBox(color: V5.gray100),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Deadline extends StatelessWidget {
  const _Deadline(this.deadline);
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
