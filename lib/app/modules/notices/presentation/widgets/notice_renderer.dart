import 'dart:async';
import 'dart:ui';

import 'package:auto_route/auto_route.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/confirm.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/common/presentation/utils/date_format_transform.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/platform_view_stretch_scroll_behavior.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/sliver_pinned_box_adapter.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_pressable.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_content_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_document_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/cubit/copy_link_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/cubit/share_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/notice_body.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/notice_image_viewer.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/tag.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/app/values/palette.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';
import 'package:url_launcher/url_launcher_string.dart';

class NoticeRenderer extends StatefulWidget {
  const NoticeRenderer({
    super.key,
    required this.notice,
    this.hideAuthorSetting = false,
  });

  final NoticeEntity notice;
  final bool hideAuthorSetting;

  @override
  State<NoticeRenderer> createState() => _NoticeRendererState();
}

class _NoticeRendererState extends State<NoticeRenderer> {
  final _controller = ScrollController();
  bool _scrolled = false;
  Timer? _deadlineTimer;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_scrollHandler);
    _scheduleDeadlineRebuild();
  }

  @override
  void didUpdateWidget(covariant NoticeRenderer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.notice.currentDeadline != widget.notice.currentDeadline) {
      _scheduleDeadlineRebuild();
    }
  }

  @override
  void dispose() {
    _deadlineTimer?.cancel();
    _controller
      ..removeListener(_scrollHandler)
      ..dispose();
    super.dispose();
  }

  /// 스크롤할 때만 다시 빌드하므로, 화면을 보는 도중 마감이 지나면 배지 색이
  /// 그대로 남는다. 마감 시각에 한 번 다시 빌드해서 배지를 마감 색으로 바꾼다.
  void _scheduleDeadlineRebuild() {
    _deadlineTimer?.cancel();
    final remaining = widget.notice.currentDeadline?.difference(DateTime.now());
    if (remaining == null || remaining.isNegative) return;
    _deadlineTimer = Timer(remaining, () {
      if (mounted) setState(() {});
    });
  }

  void _scrollHandler() {
    // 스크롤 이벤트는 매 프레임 오므로, 값이 바뀔 때만 다시 빌드한다.
    final scrolled = _controller.offset > 20;
    if (scrolled == _scrolled) return;
    setState(() => _scrolled = scrolled);
  }

  @override
  Widget build(BuildContext context) {
    // 본문 WebView도 Android의 stretch 오버스크롤에 함께 늘어나도록 한다.
    return ScrollConfiguration(
      behavior: const PlatformViewStretchScrollBehavior(),
      child: _buildScrollView(context),
    );
  }

  Widget _buildScrollView(BuildContext context) {
    return NestedScrollView(
      controller: _controller,
      headerSliverBuilder: (context, innerBoxIsScrolled) => [
        const SliverToBoxAdapter(child: SizedBox(height: 9)),
        if (widget.notice.currentDeadline != null)
          SliverPinnedBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ClipRRect(
                    borderRadius: _scrolled
                        ? BorderRadius.circular(30)
                        : BorderRadius.circular(10),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 100),
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 18,
                        ),
                        decoration: ShapeDecoration(
                          color: _scrolled
                              ? Palette.white.withValues(alpha: 0.8)
                              : widget.notice.currentDeadline!.isBefore(
                                  DateTime.now(),
                                )
                              ? Palette.grayText
                              : Palette.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: _scrolled
                                ? BorderRadius.circular(30)
                                : BorderRadius.circular(10),
                            side: BorderSide(color: Color(0xFFEFEFEF)),
                          ),
                        ),
                        child: AnimatedSize(
                          duration: const Duration(milliseconds: 100),
                          curve: Curves.easeOut,
                          child: AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 100),
                            style: DefaultTextStyle.of(context).style.merge(
                              TextStyle(
                                color: _scrolled
                                    ? widget.notice.currentDeadline!.isBefore(
                                            DateTime.now(),
                                          )
                                          ? Palette.grayText
                                          : Palette.primary
                                    : Palette.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: _scrolled
                                  ? MainAxisSize.min
                                  : MainAxisSize.max,
                              children: [
                                Text(context.t.notice.detail.deadline),
                                const SizedBox(width: 10),
                                Text(
                                  DateFormat.yMd().add_Hm().format(
                                    widget.notice.currentDeadline!.toLocal(),
                                  ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            sliver: SliverToBoxAdapter(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Assets.images.defaultProfile.image(width: 48),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.notice.author.name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Palette.black,
                        ),
                      ),
                      Text(
                        DateFormat.yMd().add_Hm().format(
                          widget.notice.createdAt.toLocal(),
                        ),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: Palette.grayText,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (!widget.hideAuthorSetting &&
              UserBloc.userOrNull(context)?.uuid == widget.notice.author.uuid)
            SliverPadding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              sliver: SliverToBoxAdapter(child: _buildAuthorSetting()),
            ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            sliver: SliverToBoxAdapter(
              child: Semantics(
                identifier: 'notice.detail.title',
                child: Text(
                  widget.notice.titles.current,
                  style: const TextStyle(
                    color: Palette.black,
                    fontSize: 25,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            sliver: SliverToBoxAdapter(
              child: Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  Tag(tag: widget.notice.category.name),
                  ...widget.notice.tags.map((tag) => Tag(tag: tag)),
                ],
              ),
            ),
          ),

          // 위에가 태그 영역
          DecoratedSliver(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: Colors.grey.shade300,
                  width: 0.5,
                ), // 윗면 테두리
                bottom: BorderSide(
                  color: Colors.grey.shade300,
                  width: 0.5,
                ), // 아랫면 테두리
              ),
            ),
            sliver: SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              sliver: SliverToBoxAdapter(
                child: Table(
                  defaultVerticalAlignment: TableCellVerticalAlignment.top,
                  columnWidths: const {
                    0: IntrinsicColumnWidth(), // max-content: 콘텐츠의 최대 너비만큼 차지
                    1: FlexColumnWidth(), // 1fr: 남은 공간을 모두 차지
                  },
                  children: [
                    // 첫 번째 행
                    TableRow(
                      children: [
                        // 첫 번째 열 (max-content) + gap-x-6 구현을 위해 우측 패딩 적용
                        Padding(
                          padding: EdgeInsets.only(
                            right: 24.0,
                            bottom: 6.0,
                          ), // gap-x-6 (24px), gap-y-3 (12px)
                          child: Row(
                            children: [
                              Assets.icons.calendarBlank.svg(
                                width: 14,
                                height: 14,
                                colorFilter: const ColorFilter.mode(
                                  Palette.grayText,
                                  BlendMode.srcIn,
                                ),
                              ),
                              SizedBox(width: 6.0),
                              Text(
                                context.t.notice.detail.createdAt,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Palette.grayText,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // 두 번째 열 (1fr)
                        Padding(
                          padding: EdgeInsets.only(
                            bottom: 6.0,
                          ), // gap-y-3 (12px)
                          child: Text(
                            DateFromatTransForm(
                              widget.notice.createdAt,
                              context.t.$meta.locale,
                            ),
                            style: TextStyle(
                              fontSize: 14,
                              color: Palette.grayText,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                    TableRow(
                      children: [
                        Padding(
                          padding: EdgeInsets.only(right: 24.0, bottom: 6.0),
                          child: Row(
                            children: [
                              Assets.icons.eye.svg(
                                width: 14,
                                height: 14,
                                colorFilter: const ColorFilter.mode(
                                  Palette.grayText,
                                  BlendMode.srcIn,
                                ),
                              ),
                              SizedBox(width: 6.0),
                              Text(
                                context.t.notice.detail.views,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Palette.grayText,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // 두 번째 열 (1fr)
                        Padding(
                          padding: EdgeInsets.only(
                            bottom: 6.0,
                          ), // gap-y-3 (12px)
                          child: Text(
                            '${widget.notice.views}',
                            style: TextStyle(
                              fontSize: 14,
                              color: Palette.grayText,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),

                    if (widget.notice.crawledUrl != null)
                      TableRow(
                        children: [
                          Padding(
                            padding: EdgeInsets.only(right: 24.0, bottom: 6.0),
                            child: Row(
                              children: [
                                Assets.icons.linkDiagonal.svg(
                                  width: 14,
                                  height: 14,
                                  colorFilter: const ColorFilter.mode(
                                    Palette.grayText,
                                    BlendMode.srcIn,
                                  ),
                                ),
                                SizedBox(width: 6.0),
                                Text(
                                  context.t.notice.detail.crawledUrl,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Palette.grayText,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // 두 번째 열 (1fr)
                          Padding(
                            padding: EdgeInsets.only(
                              bottom: 6.0,
                            ), // gap-y-3 (12px)
                            child: TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: Size.zero,
                                padding: EdgeInsets.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () async {
                                await launchUrlString(
                                  widget.notice.crawledUrl!,
                                );
                              },
                              child: Text(
                                widget.notice.crawledUrl!,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Palette.grayText,
                                  fontWeight: FontWeight.w400,
                                  decoration: TextDecoration.underline, // 밑줄 추가
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                    if (widget.notice.documents.isNotEmpty)
                      TableRow(
                        children: [
                          Padding(
                            padding: EdgeInsets.only(right: 24.0, bottom: 6.0),
                            child: Row(
                              children: [
                                Assets.icons.paperclip.svg(
                                  width: 14,
                                  height: 14,
                                  colorFilter: const ColorFilter.mode(
                                    Palette.grayText,
                                    BlendMode.srcIn,
                                  ),
                                ),
                                SizedBox(width: 6.0),
                                Text(
                                  context.t.notice.detail.documents,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Palette.grayText,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // 두 번째 열 (1fr)
                          Padding(
                            padding: EdgeInsets.only(
                              bottom: 6.0,
                            ), // gap-y-3 (12px)
                            child: Column(
                              children: [
                                ...widget.notice.documents.map(
                                  (doc) => Padding(
                                    padding: const EdgeInsets.only(bottom: 3.0),
                                    child: TextButton(
                                      onPressed: () async {
                                        if (doc.isImage) {
                                          await NoticeImageViewer.show(
                                            context,
                                            images: [
                                              CachedNetworkImageProvider(
                                                doc.url,
                                              ),
                                            ],
                                          );
                                          return;
                                        }
                                        await launchUrlString(doc.url);
                                      },
                                      style: TextButton.styleFrom(
                                        minimumSize: Size.zero,
                                        padding: EdgeInsets.zero,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      child: Text(
                                        doc.name,
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: Palette.grayText,
                                          fontWeight: FontWeight.w400,
                                          decoration: TextDecoration.underline,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),

          // 이미지 영역
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            sliver: SliverList.separated(
              itemCount: widget.notice.images.length,
              itemBuilder: (context, index) => Container(
                decoration: const ShapeDecoration(
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: Palette.grayBorder),
                    borderRadius: BorderRadius.all(Radius.circular(10)),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: const BorderRadius.all(Radius.circular(10)),
                  child: GestureDetector(
                    onTap: () => NoticeImageViewer.show(
                      context,
                      images: widget.notice.images,
                      initialIndex: index,
                    ),
                    child: Hero(
                      tag: NoticeImageHeroTag(widget.notice.images[index]),
                      child: Image(
                        image: noticeImagePreview(
                          context,
                          widget.notice.images[index],
                        ),
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              ),
              separatorBuilder: (_, _) => const SizedBox(height: 18),
            ),
          ),

          // 여기에 내용 추가 및 AI 요약 추가
          if (widget.notice.summary?.isNotEmpty ?? false)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              sliver: SliverToBoxAdapter(
                child: Container(
                  padding: const EdgeInsets.only(left: 14, top: 2, bottom: 2),
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        color: Palette.primary.withValues(alpha: 0.3),
                        width: 2,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Assets.icons.sparkle.svg(
                            width: 14,
                            height: 14,
                            colorFilter: const ColorFilter.mode(
                              Palette.primary,
                              BlendMode.srcIn,
                            ),
                          ),
                          SizedBox(width: 4.0),
                          Text(
                            context.t.notice.detail.summary,
                            style: TextStyle(
                              fontSize: 12,
                              color: Palette.primary,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 6.0),
                      Text(
                        widget.notice.summary!,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.6,
                          color: Palette.black.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // 본문 영역
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            sliver: SliverToBoxAdapter(
              child: NoticeBody(body: widget.notice.contents.current),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            sliver: SliverToBoxAdapter(
              child: Wrap(
                spacing: 8,
                runSpacing: 10,
                children: [
                  ...NoticeReaction.values.map(
                    (reaction) => _ChipButton(
                      identifier: 'notice.detail.reaction.${reaction.name}',
                      isToggle: true,
                      onPressed: () {
                        AnalyticsRepository.click(
                          AnalyticsEvent.noticeReaction(
                            widget.notice.id,
                            reaction,
                            PageSource.detail,
                          ),
                        );
                        if (UserBloc.userOrNull(context) == null) {
                          return context.showToast(
                            context.t.user.login.description,
                          );
                        }
                        context.read<NoticeBloc>().add(
                          widget.notice.reacted(reaction)
                              ? NoticeEvent.removeReaction(reaction)
                              : NoticeEvent.addReaction(reaction),
                        );
                      },
                      isSelected: widget.notice.reacted(reaction),
                      icon: reaction.icon(widget.notice.reacted(reaction)),
                      text: widget.notice.reactionsBy(reaction).toString(),
                    ),
                  ),
                  _ChipButton(
                    identifier: 'notice.detail.share',
                    onPressed: () {
                      AnalyticsRepository.click(
                        AnalyticsEvent.noticeShare(
                          widget.notice.id,
                          PageSource.detail,
                        ),
                      );
                      context.read<ShareCubit>().share(widget.notice);
                    },
                    icon: Assets.icons.share.svg(),
                    text: context.t.notice.detail.share,
                  ),
                  _ChipButton(
                    identifier: 'notice.detail.copy',
                    onPressed: () async {
                      AnalyticsRepository.click(
                        AnalyticsEvent.noticeCopy(widget.notice.id),
                      );
                      final result = await context
                          .read<CopyLinkCubit>()
                          .copyLink(widget.notice);
                      if (!result || !context.mounted) return;
                      context.showToast(
                        context.t.notice.detail.copied,
                        type: ToastType.success,
                      );
                    },
                    icon: Assets.icons.link.svg(),
                    text: context.t.notice.detail.copy,
                  ),
                  _ChipButton(
                    onPressed: () async {
                      AnalyticsRepository.click(
                        AnalyticsEvent.noticeReport(widget.notice.id),
                      );
                      if (UserBloc.userOrNull(context) == null) {
                        return context.showToast(
                          context.t.user.login.description,
                        );
                      }
                      final result = await context.showDialog<bool>(
                        title: context.t.notice.detail.report,
                        content: context.t.notice.detail.reportDescription,
                        onConfirm: (context) => Navigator.pop(context, true),
                      );
                      if (result != true || !context.mounted) return;
                      context.showToast(
                        context.t.notice.detail.reported,
                        type: ToastType.success,
                      );
                      context.router.maybePop();
                    },
                    icon: Assets.icons.flag.svg(),
                    text: context.t.notice.detail.report,
                  ),
                  _ChipButton(
                    icon: Assets.icons.warningTriangle.svg(
                      colorFilter: const ColorFilter.mode(
                        Palette.black,
                        BlendMode.srcIn,
                      ),
                    ),
                    onPressed: () async {
                      AnalyticsRepository.click(
                        AnalyticsEvent.noticeBlock(widget.notice.id),
                      );
                      if (UserBloc.userOrNull(context) == null) {
                        return context.showToast(
                          context.t.user.login.description,
                        );
                      }
                      final result = await context.showDialog<bool>(
                        title: context.t.notice.detail.block,
                        content: context.t.notice.detail.blockDescription,
                        onConfirm: (context) => Navigator.pop(context, true),
                      );
                      if (result != true || !context.mounted) return;
                      context.showToast(
                        context.t.notice.detail.blocked,
                        type: ToastType.success,
                      );
                      context.router.maybePop();
                    },
                    text: context.t.notice.detail.block,
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            sliver: SliverList.separated(
              itemBuilder: (context, index) {
                final previousDeadline = index == 0
                    ? widget.notice.deadline
                    : widget.notice.additionalContents.locales
                          .elementAt(index - 1)
                          .deadline;
                final additional = widget.notice.additionalContents.locales
                    .elementAt(index);
                return Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 18,
                    horizontal: 20,
                  ),
                  decoration: const BoxDecoration(
                    borderRadius: BorderRadius.all(Radius.circular(10)),
                    color: Palette.grayLight,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            context.t.notice.additional.title,
                            style: const TextStyle(
                              height: 1,
                              fontSize: 20,
                              color: Palette.black,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            DateFormat.yMd().add_Hm().format(
                              additional.createdAt.toLocal(),
                            ),
                            style: const TextStyle(
                              fontSize: 16,
                              color: Palette.grayText,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (additional.deadline != null &&
                          additional.deadline != previousDeadline) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 13,
                          ),
                          decoration: const BoxDecoration(
                            borderRadius: BorderRadius.all(Radius.circular(15)),
                            border: Border.fromBorderSide(
                              BorderSide(color: Palette.primary),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                context.t.notice.additional.deadline,
                                style: const TextStyle(
                                  fontSize: 16,
                                  color: Palette.primary,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Row(
                                children: [
                                  Text(
                                    DateFormat.yMd().add_Hm().format(
                                      previousDeadline!.toLocal(),
                                    ),
                                    style: const TextStyle(
                                      fontSize: 18,
                                      color: Palette.black,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  Assets.icons.nextArrow.svg(
                                    width: 20,
                                    height: 20,
                                  ),
                                ],
                              ),
                              Text(
                                DateFormat.yMd().add_Hm().format(
                                  additional.deadline!.toLocal(),
                                ),
                                style: const TextStyle(
                                  fontSize: 16,
                                  color: Palette.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      Text(
                        widget.notice.additionalContents[index].content,
                        style: const TextStyle(
                          fontSize: 18,
                          color: Palette.grayText,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                );
              },
              separatorBuilder: (_, _) => const SizedBox(height: 18),
              itemCount: widget.notice.additionalContents.locales.length,
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 9)),
        ],
      ),
    );
  }

  Container _buildAuthorSetting() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: const BoxDecoration(
        color: Palette.grayLight,
        border: Border.symmetric(
          horizontal: BorderSide(color: Palette.grayBorder),
        ),
      ),
      child: Builder(
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _AuthorSettingAction(
              onPressed: () {
                AnalyticsRepository.click(
                  AnalyticsEvent.noticeEdit(widget.notice.id),
                );
                const NoticeEditRoute().push(context);
              },
              icon: Assets.icons.editPencil,
              text: context.t.notice.settings.edit.action,
            ),
            _AuthorSettingAction(
              onPressed: () async {
                AnalyticsRepository.click(
                  AnalyticsEvent.noticeDelete(widget.notice.id),
                );
                final result = await context.showDialog<bool>(
                  title: context.t.notice.settings.delete.title,
                  content: context.t.notice.settings.delete.description,
                  onConfirm: (context) => Navigator.pop(context, true),
                );
                if (result != true || !context.mounted) return;
                final bloc = context.read<NoticeBloc>();
                final blocker = bloc.stream.firstWhere((s) => s.isDeleted);
                bloc.add(const NoticeEvent.delete());
                await blocker;
                if (!context.mounted) return;
                context.maybePop();
              },
              icon: Assets.icons.delete,
              text: context.t.notice.settings.delete.action,
            ),
            if (!widget.notice.isPublished)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _AuthorSettingAction(
                    onPressed: () async {
                      AnalyticsRepository.click(
                        AnalyticsEvent.noticeSendNotification(widget.notice.id),
                      );
                      final result = await context.showDialog<bool>(
                        title: context.t.notice.settings.sendNotification.title,
                        content: context
                            .t
                            .notice
                            .settings
                            .sendNotification
                            .description,
                        onConfirm: (context) => Navigator.pop(context, true),
                      );
                      if (result != true || !context.mounted) return;
                      final bloc = context.read<NoticeBloc>();
                      final blocker = bloc.stream.firstWhere((s) => s.isLoaded);
                      bloc.add(const NoticeEvent.sendNotification());
                      await blocker;
                    },
                    icon: Assets.icons.bell,
                    text: context.t.notice.settings.sendNotification.action,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 9),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: const BoxDecoration(
                        border: Border.fromBorderSide(
                          BorderSide(color: Palette.primary),
                        ),
                        borderRadius: BorderRadius.all(Radius.circular(100)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Assets.icons.warningTriangle.svg(width: 14),
                          const SizedBox(width: 5),
                          Text(
                            context.t.notice.settings.sendNotification.caution,
                            style: const TextStyle(
                              color: Palette.primary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _AuthorSettingAction extends StatelessWidget {
  const _AuthorSettingAction({
    required this.icon,
    required this.text,
    required this.onPressed,
  });

  final SvgGenImage icon;
  final String text;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ZigglePressable(
      onPressed: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 18),
        child: Row(
          children: [
            icon.svg(width: 20),
            const SizedBox(width: 10),
            Text(
              text,
              style: const TextStyle(color: Palette.grayText, fontSize: 16),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChipButton extends StatelessWidget {
  const _ChipButton({
    this.identifier,
    this.isToggle = false,
    this.isSelected = false,
    required this.icon,
    required this.onPressed,
    required this.text,
  });

  /// E2E 테스트가 버튼을 찾을 때 쓰는 식별자. 읽기 이름에는 영향이 없다.
  final String? identifier;

  /// 켜고 끄는 버튼이면 선택 상태를 읽기 정보에도 알린다.
  final bool isToggle;
  final bool isSelected;
  final Widget icon;
  final VoidCallback onPressed;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      identifier: identifier,
      selected: isToggle ? isSelected : null,
      child: _buildButton(),
    );
  }

  Widget _buildButton() {
    return ZigglePressable(
      onPressed: onPressed,
      decoration: BoxDecoration(
        color: isSelected ? Palette.black : Palette.grayLight,
        borderRadius: BorderRadius.circular(25),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 30, height: 30, child: icon),
            const SizedBox(width: 4),
            Text(
              text,
              style: TextStyle(
                color: isSelected ? Palette.grayLight : Palette.black,
                fontSize: 16,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
