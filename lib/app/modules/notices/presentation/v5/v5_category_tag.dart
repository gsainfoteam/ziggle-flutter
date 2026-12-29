import 'package:flutter/widgets.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/domain/enums/api_channel.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_category.dart';
import 'package:ziggle/gen/strings.g.dart';

enum V5NoticeCategory {
  academic(V5.categoryAcademicBg, V5.categoryAcademicFg),
  house(V5.categoryHouseBg, V5.categoryHouseFg),
  recruit(V5.categoryRecruitBg, V5.categoryRecruitFg),
  event(V5.categoryEventBg, V5.categoryEventFg),
  general(V5.categoryGeneralBg, V5.categoryGeneralFg);

  const V5NoticeCategory(this.background, this.foreground);

  final Color background;
  final Color foreground;

  static V5NoticeCategory resolve(
    NoticeEntity notice, {
    String? houseUnionAuthorId,
  }) => resolveFrom(
    category: notice.category,
    authorUuid: notice.author.uuid,
    houseUnionAuthorId: houseUnionAuthorId,
  );

  static V5NoticeCategory resolveFrom({
    required NoticeCategory category,
    required String authorUuid,
    String? houseUnionAuthorId,
  }) {
    final houseId = houseUnionAuthorId ?? ApiChannel.byMode().houseUnionAuthorId;
    if (houseId.isNotEmpty && authorUuid == houseId) {
      return V5NoticeCategory.house;
    }
    return switch (category) {
      NoticeCategory.academic => V5NoticeCategory.academic,
      NoticeCategory.recruit => V5NoticeCategory.recruit,
      NoticeCategory.event => V5NoticeCategory.event,
      NoticeCategory.club || NoticeCategory.etc => V5NoticeCategory.general,
    };
  }

  String label(BuildContext context) {
    final tags = context.t.v5.categoryTag;
    return switch (this) {
      V5NoticeCategory.academic => tags.academic,
      V5NoticeCategory.house => tags.house,
      V5NoticeCategory.recruit => tags.recruit,
      V5NoticeCategory.event => tags.event,
      V5NoticeCategory.general => tags.general,
    };
  }
}

enum V5CategoryTagSize {
  medium(
    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    minHeight: 24,
    textStyle: V5.tag13,
  ),
  large(
    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    minHeight: 31,
    textStyle: V5.tag14,
  );

  const V5CategoryTagSize({
    required this.padding,
    required this.minHeight,
    required this.textStyle,
  });

  final EdgeInsets padding;
  final double minHeight;
  final TextStyle textStyle;
}

class V5CategoryTag extends StatelessWidget {
  V5CategoryTag({
    super.key,
    required NoticeEntity notice,
    this.size = V5CategoryTagSize.medium,
    String? houseUnionAuthorId,
  }) : category = V5NoticeCategory.resolve(
         notice,
         houseUnionAuthorId: houseUnionAuthorId,
       );

  const V5CategoryTag.category({
    super.key,
    required this.category,
    this.size = V5CategoryTagSize.medium,
  });

  final V5NoticeCategory category;
  final V5CategoryTagSize size;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: size.minHeight),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: category.background,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Padding(
          padding: size.padding,
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              category.label(context),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: size.textStyle.copyWith(
                color: category.foreground,
                letterSpacing: 0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
