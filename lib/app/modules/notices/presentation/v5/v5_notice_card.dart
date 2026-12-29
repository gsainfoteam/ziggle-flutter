import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:ziggle/app/modules/common/presentation/utils/cover_resize_image.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_flame_icon.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_haptics.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_skeleton.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_time_ago.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/app/modules/notices/presentation/functions/preview_text.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/fonts.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

import 'v5_category_tag.dart';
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
    final body = images.isEmpty
        ? (previewBody ?? previewText(notice.contents.current)).trim()
        : '';
    final deadline = previewDeadline ?? notice.currentDeadline;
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
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    _MetaRow(
                      tag: V5CategoryTag(notice: notice),
                      author: Text(
                        notice.group?.name ?? notice.author.name,
                        style: V5.label14.copyWith(letterSpacing: 0),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      time: Text(
                        preview
                            ? context.t.v5.compose.justNow
                            : v5TimeAgo(context, notice.createdAt),
                        style: V5.caption13.copyWith(
                          color: V5.gray600,
                          letterSpacing: 0,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      deadline: deadline == null
                          ? null
                          : V5DeadlineChip(deadline),
                    ),
                    Text(
                      notice.titles.current,
                      style: V5.title18.copyWith(letterSpacing: 0),
                    ),
                    if (images.isNotEmpty)
                      _Thumbnails(images)
                    else if (body.isNotEmpty)
                      Text(
                        body,
                        style: V5.body14.copyWith(
                          color: V5.gray600,
                          letterSpacing: 0,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              Row(
                children: [
                  Semantics(
                    identifier: '$id.like',
                    button: true,
                    label: context.t.v5.fire,
                    selected: liked,
                    child: GestureDetector(
                      onTapDown: !liked && onLike != null
                          ? (_) => V5Haptics.prepareFlame()
                          : null,
                      onTap: onLike,
                      behavior: HitTestBehavior.opaque,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 50,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 12, 12),
                          child: SizedBox(
                            height: 28,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              spacing: 4,
                              children: [
                                V5FlameIcon(active: liked, size: 28),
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
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 10, 6, 12),
                        child: SizedBox(
                          width: 24,
                          height: 28,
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
                  ),
                  Semantics(
                    identifier: '$id.share',
                    button: true,
                    label: context.t.v5.share,
                    child: GestureDetector(
                      onTap: onShare,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(6, 10, 16, 12),
                        child: SizedBox(
                          width: 24,
                          height: 28,
                          child: Center(
                            child: icons.share.svg(width: 24, height: 24),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaRow extends MultiChildRenderObjectWidget {
  _MetaRow({
    required Widget tag,
    required Widget author,
    required Widget time,
    Widget? deadline,
  }) : super(children: [tag, author, time, ?deadline]);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMetaRow();
}

class _MetaParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderMetaRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _MetaParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _MetaParentData> {
  static const _gap = 8.0;
  static const _minHeight = 24.0;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _MetaParentData) {
      child.parentData = _MetaParentData();
    }
  }

  @override
  void performLayout() {
    final maxWidth = constraints.maxWidth;
    final tag = firstChild!;
    final author = childAfter(tag)!;
    final time = childAfter(author)!;
    final deadline = childAfter(time);

    var availableLeft = maxWidth;
    if (deadline != null) {
      deadline.layout(
        BoxConstraints(maxWidth: maxWidth),
        parentUsesSize: true,
      );
      availableLeft = max(0, maxWidth - deadline.size.width - _gap);
    }

    tag.layout(
      BoxConstraints(maxWidth: availableLeft),
      parentUsesSize: true,
    );

    final afterTag = max(0.0, availableLeft - tag.size.width - _gap);
    time.layout(
      BoxConstraints(maxWidth: afterTag),
      parentUsesSize: true,
    );

    final authorMax = max(0.0, afterTag - time.size.width - _gap);
    author.layout(
      BoxConstraints(maxWidth: authorMax),
      parentUsesSize: true,
    );

    var height = max(_minHeight, max(tag.size.height, time.size.height));
    if (author.size.width > 0) {
      height = max(height, author.size.height);
    }
    if (deadline != null) {
      height = max(height, deadline.size.height);
    }

    size = constraints.constrain(Size(maxWidth, height));

    double centerY(RenderBox child) => (size.height - child.size.height) / 2;

    (tag.parentData! as _MetaParentData).offset = Offset(0, centerY(tag));
    final authorX = tag.size.width + _gap;
    (author.parentData! as _MetaParentData).offset = Offset(
      authorX,
      centerY(author),
    );
    final timeX = author.size.width > 0
        ? authorX + author.size.width + _gap
        : authorX;
    (time.parentData! as _MetaParentData).offset = Offset(timeX, centerY(time));

    if (deadline != null) {
      (deadline.parentData! as _MetaParentData).offset = Offset(
        max(0, size.width - deadline.size.width),
        centerY(deadline),
      );
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    var child = firstChild;
    while (child != null) {
      final data = child.parentData! as _MetaParentData;
      if (child.size.width > 0 && child.size.height > 0) {
        context.paintChild(child, data.offset + offset);
      }
      child = data.nextSibling;
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

class _Thumbnails extends StatelessWidget {
  const _Thumbnails(this.images);
  final List<ImageProvider> images;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = max(0.0, min(105.0, (constraints.maxWidth - 14) / 3));
        final pixels = max(
          1,
          (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
        );
        const radius = BorderRadius.all(Radius.circular(10));
        return Row(
          spacing: 7,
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
                  child: V5SkeletonImage(
                    width: size,
                    height: size,
                    radius: 10,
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
