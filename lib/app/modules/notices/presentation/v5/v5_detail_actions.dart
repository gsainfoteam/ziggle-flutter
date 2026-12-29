import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_dialog.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_flame_icon.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_haptics.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_pressable.dart';
import 'package:ziggle/app/modules/core/data/dio/status_code.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/cubit/copy_link_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/cubit/share_cubit.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

class V5DetailActions extends StatelessWidget {
  const V5DetailActions({super.key, required this.notice});
  final NoticeEntity notice;

  // Match classic UI's reaction order and Icon(Emojis.*) rendering exactly
  // (excluding fire, which is rendered by FireHero above).
  static final _emojiReactions = [
    for (final reaction in NoticeReaction.values)
      if (reaction != NoticeReaction.like) reaction,
  ];

  void _react(BuildContext context, NoticeReaction reaction) {
    AnalyticsRepository.click(
      AnalyticsEvent.noticeReaction(notice.id, reaction, PageSource.detail),
    );
    if (UserBloc.userOrNull(context) == null) {
      return context.showToast(context.t.user.login.description);
    }
    final active = !notice.reacted(reaction);
    if (reaction == NoticeReaction.like) {
      V5Haptics.fire(active);
    } else {
      V5Haptics.reaction();
    }
    context.read<NoticeBloc>().add(
      active
          ? NoticeEvent.addReaction(reaction)
          : NoticeEvent.removeReaction(reaction),
    );
  }

  Future<void> _bookmark(BuildContext context) async {
    if (UserBloc.userOrNull(context) == null) {
      return context.showToast(context.t.user.login.description);
    }
    V5Haptics.bookmark();
    try {
      await context.read<NoticeBloc>().toggleBookmark();
    } catch (e) {
      V5Haptics.error();
      if (context.mounted) {
        context.showToast(context.t.v5.saveFailed, statusCode: e.statusCode);
      }
    }
  }

  Future<void> _reportOrBlock(
    BuildContext context, {
    required bool block,
  }) async {
    AnalyticsRepository.click(
      block
          ? AnalyticsEvent.noticeBlock(notice.id)
          : AnalyticsEvent.noticeReport(notice.id),
    );
    if (UserBloc.userOrNull(context) == null) {
      return context.showToast(context.t.user.login.description);
    }
    final labels = context.t.notice.detail;
    final confirmed = await V5Dialog(
      title: block ? labels.block : labels.report,
      description: block ? labels.blockDescription : labels.reportDescription,
      confirmLabel: block ? labels.block : labels.report,
      danger: true,
    ).show(context);
    if (!confirmed || !context.mounted) return;
    context.showToast(
      block ? labels.blocked : labels.reported,
      type: ToastType.success,
    );
    context.router.maybePop();
  }

  static String _reactionLabel(BuildContext context, NoticeReaction reaction) {
    final a11y = context.t.v5.a11y;
    return switch (reaction) {
      NoticeReaction.like => context.t.v5.fire,
      NoticeReaction.crying => a11y.reactionCrying,
      NoticeReaction.surprised => a11y.reactionSurprised,
      NoticeReaction.thinking => a11y.reactionThinking,
      NoticeReaction.sad => a11y.reactionSad,
    };
  }

  @override
  Widget build(BuildContext context) {
    final labels = context.t.notice.detail;
    final icons = Assets.icons.v5;
    final liked = notice.reacted(NoticeReaction.like);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        spacing: 16,
        children: [
          Semantics(
            identifier: 'notice.detail.reaction.like',
            label: '${context.t.v5.fire} ${notice.likes}',
            onTap: () => _react(context, NoticeReaction.like),
            button: true,
            selected: liked,
            excludeSemantics: true,
            child: ZigglePressable(
              onTapDown: !liked
                  ? () {
                      if (UserBloc.userOrNull(context) != null) {
                        V5Haptics.prepareFlame();
                      }
                    }
                  : null,
              onPressed: () => _react(context, NoticeReaction.like),
              behavior: HitTestBehavior.opaque,
              haptic: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: liked ? V5.orange50 : V5.gray100,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: liked ? V5.orange500 : Colors.transparent,
                        width: 1.5,
                      ),
                    ),
                    child: V5FlameIcon(active: liked, size: 42),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 24),
                    child: Text(
                      '${notice.likes}',
                      textAlign: TextAlign.center,
                      style: V5.label16Semi.copyWith(
                        color: liked ? V5.orange500 : V5.gray900,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final reaction in _emojiReactions)
                _EmojiChip(
                  identifier: 'notice.detail.reaction.${reaction.name}',
                  label: _reactionLabel(context, reaction),
                  icon: reaction.icon(notice.reacted(reaction)),
                  count: notice.reactionsBy(reaction),
                  selected: notice.reacted(reaction),
                  onPressed: () => _react(context, reaction),
                ),
            ],
          ),
          const Divider(height: 1, thickness: 1, color: V5.gray200),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _ActionCircle(
                identifier: 'notice.detail.bookmark',
                icon: notice.isBookmarked
                    ? icons.footerBookmarkActive
                    : icons.footerBookmark,
                label: context.t.v5.bookmark,
                selected: notice.isBookmarked,
                onPressed: () => _bookmark(context),
              ),
              _ActionCircle(
                identifier: 'notice.detail.share',
                icon: icons.footerShare,
                label: labels.share,
                onPressed: () {
                  AnalyticsRepository.click(
                    AnalyticsEvent.noticeShare(notice.id, PageSource.detail),
                  );
                  context.read<ShareCubit>().share(notice);
                },
              ),
              _ActionCircle(
                identifier: 'notice.detail.copy',
                icon: icons.footerLink,
                label: labels.copy,
                onPressed: () async {
                  AnalyticsRepository.click(
                    AnalyticsEvent.noticeCopy(notice.id),
                  );
                  final copied = await context.read<CopyLinkCubit>().copyLink(
                    notice,
                  );
                  if (copied && context.mounted) {
                    V5Haptics.success();
                    context.showToast(labels.copied, type: ToastType.success);
                  }
                },
              ),
            ],
          ),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 4,
            children: [
              _ReportBlockAction(
                identifier: 'notice.detail.report',
                icon: icons.reportFlag,
                label: context.t.v5.reportNotice,
                onPressed: () => _reportOrBlock(context, block: false),
              ),
              ExcludeSemantics(
                child: Text(
                  '·',
                  style: V5.caption13.copyWith(color: V5.gray400),
                ),
              ),
              _ReportBlockAction(
                identifier: 'notice.detail.block',
                icon: icons.blockSlash,
                label: labels.block,
                onPressed: () => _reportOrBlock(context, block: true),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmojiChip extends StatelessWidget {
  const _EmojiChip({
    required this.identifier,
    required this.label,
    required this.icon,
    required this.count,
    required this.selected,
    required this.onPressed,
  });

  final String identifier;
  final String label;
  final Widget icon;
  final int count;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: identifier,
    label: '$label $count',
    onTap: onPressed,
    button: true,
    selected: selected,
    excludeSemantics: true,
    child: ZigglePressable(
      onPressed: onPressed,
      behavior: HitTestBehavior.opaque,
      haptic: false,
      decoration: BoxDecoration(
        color: selected ? V5.orange50 : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 7,
          children: [
            SizedBox.square(
              dimension: 28,
              child: Center(
                child: IconTheme(
                  data: const IconThemeData(size: 28),
                  child: icon,
                ),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 18),
              child: Text(
                '$count',
                style: V5.label14Bold.copyWith(
                  color: selected ? V5.orange500 : V5.gray600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ActionCircle extends StatelessWidget {
  const _ActionCircle({
    required this.identifier,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.selected,
  });

  final String identifier;
  final SvgGenImage icon;
  final String label;
  final VoidCallback onPressed;
  final bool? selected;

  // Fixed 84pt slot = 52pt circle + 32pt circle-to-circle gap, keeping the
  // center action aligned to screen center regardless of label widths.
  static const _slotWidth = 84.0;

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: identifier,
    button: true,
    selected: selected,
    child: ZigglePressable(
      onPressed: onPressed,
      behavior: HitTestBehavior.opaque,
      haptic: false,
      child: SizedBox(
        width: _slotWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          spacing: 6,
          children: [
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: V5.gray100,
                shape: BoxShape.circle,
              ),
              child: icon.svg(width: 22, height: 22),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: V5.caption13.copyWith(color: V5.gray900),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ReportBlockAction extends StatelessWidget {
  const _ReportBlockAction({
    required this.identifier,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final String identifier;
  final SvgGenImage icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: identifier,
    button: true,
    child: ZigglePressable(
      onPressed: onPressed,
      behavior: HitTestBehavior.opaque,
      haptic: false,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            icon.svg(width: 16, height: 16),
            Flexible(
              child: Text(
                label,
                style: V5.caption13.copyWith(color: V5.gray500),
                softWrap: true,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
