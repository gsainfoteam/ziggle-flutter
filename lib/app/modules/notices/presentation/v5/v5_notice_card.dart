import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/date_time.dart';
import 'package:ziggle/app/modules/common/presentation/utils/cover_resize_image.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_flame_icon.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_skeleton.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/fonts.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

import 'v5_deadline_chip.dart';

class V5NoticeCard extends StatelessWidget {
  const V5NoticeCard({
    super.key,
    required this.notice,
    required this.onOpen,
    required this.onLike,
    required this.onBookmark,
    required this.onShare,
  }) : previewBody = null,
       previewDeadline = null;

  const V5NoticeCard.preview({
    super.key,
    required this.notice,
    required String body,
    required DateTime? deadline,
  }) : previewBody = body,
       previewDeadline = deadline,
       onOpen = null,
       onLike = null,
       onBookmark = null,
       onShare = null;

  final String? previewBody;
  final DateTime? previewDeadline;
  final NoticeEntity notice;
  final VoidCallback? onOpen;
  final VoidCallback? onLike;
  final VoidCallback? onBookmark;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    final icons = Assets.icons.v5;
    final preview = previewBody != null;
    final liked = !preview && notice.reacted(NoticeReaction.like);
    final images = notice.images;
    final id = 'notice.card.${notice.id}';
    return Semantics(
      identifier: id,
      child: GestureDetector(
        onTap: onOpen,
        behavior: HitTestBehavior.opaque,
        child: DecoratedBox(
          decoration: V5.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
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
                                    style: V5.label14.copyWith(
                                      color: V5.gray600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  preview
                                      ? context.t.v5.compose.justNow
                                      : notice.createdAt.getTimeAgo(context),
                                  style: V5.caption12.copyWith(
                                    color: V5.gray400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if ((previewDeadline ?? notice.currentDeadline)
                              case final deadline?) ...[
                            const SizedBox(width: 8),
                            V5DeadlineChip(deadline),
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
                            previewBody ?? notice.contents.current,
                            style: V5.caption12.copyWith(color: V5.gray400),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          )
                        else
                          _Thumbnails(images),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 2),
                child: Row(
                  children: [
                    Semantics(
                      identifier: '$id.like',
                      button: true,
                      label: context.t.v5.fire,
                      selected: liked,
                      child: GestureDetector(
                        onTap: onLike,
                        behavior: HitTestBehavior.opaque,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.only(left: 10, right: 12),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              spacing: 4,
                              children: [
                                V5FlameIcon(active: liked, size: 32),
                                Text(
                                  preview ? '0' : '${notice.likes}',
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
                      ),
                    ),
                    const Spacer(),
                    Semantics(
                      identifier: '$id.bookmark',
                      button: true,
                      label: context.t.v5.bookmarks,
                      selected: !preview && notice.isBookmarked,
                      child: GestureDetector(
                        onTap: onBookmark,
                        behavior: HitTestBehavior.opaque,
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: Center(
                            child:
                                (!preview && notice.isBookmarked
                                        ? icons.bookmark
                                        : icons.bookmarkEmpty)
                                    .svg(width: 24, height: 24),
                          ),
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
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: Center(
                            child: icons.share.svg(width: 24, height: 24),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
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
                    frameBuilder: (_, child, frame, wasSynchronouslyLoaded) {
                      if (wasSynchronouslyLoaded || frame != null) return child;
                      return V5SkeletonBox(
                        width: size,
                        height: size,
                        radius: 4,
                      );
                    },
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
