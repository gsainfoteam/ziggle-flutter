import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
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

  static const _reactions = [
    NoticeReaction.like,
    NoticeReaction.surprised,
    NoticeReaction.crying,
    NoticeReaction.thinking,
    NoticeReaction.sad,
  ];

  void _react(BuildContext context, NoticeReaction reaction) {
    AnalyticsRepository.click(
      AnalyticsEvent.noticeReaction(notice.id, reaction, PageSource.detail),
    );
    if (UserBloc.userOrNull(context) == null) {
      return context.showToast(context.t.user.login.description);
    }
    context.read<NoticeBloc>().add(
      notice.reacted(reaction)
          ? NoticeEvent.removeReaction(reaction)
          : NoticeEvent.addReaction(reaction),
    );
  }

  Future<void> _bookmark(BuildContext context) async {
    if (UserBloc.userOrNull(context) == null) {
      return context.showToast(context.t.user.login.description);
    }
    try {
      await context.read<NoticeBloc>().toggleBookmark();
    } catch (e) {
      if (context.mounted) {
        context.showToast(context.t.v5.saveFailed, statusCode: e.statusCode);
      }
    }
  }

  Widget _icon(NoticeReaction reaction) {
    if (reaction == NoticeReaction.like) {
      final selected = notice.reacted(reaction);
      return SizedBox(
        width: selected ? 30 : 24.5,
        height: 30,
        child: Center(
          child:
              (selected
                      ? Assets.icons.v5.detailFire
                      : Assets.icons.v5.detailFireEmpty)
                  .svg(),
        ),
      );
    }
    // Keep the API's sad reaction key while displaying the v5 glyph.
    return Text(
      reaction == NoticeReaction.sad ? '☹' : reaction.emoji,
      style: const TextStyle(fontFamily: 'TossFace', fontSize: 30, height: 1),
    );
  }

  @override
  Widget build(BuildContext context) {
    final labels = context.t.notice.detail;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 10,
        children: [
          for (final reaction in _reactions)
            _Chip(
              identifier: 'notice.detail.reaction.${reaction.name}',
              icon: _icon(reaction),
              text: notice.reactionsBy(reaction).toString(),
              selected: notice.reacted(reaction),
              bold: reaction == NoticeReaction.like,
              onPressed: () => _react(context, reaction),
            ),
          _Chip(
            identifier: 'notice.detail.bookmark',
            icon:
                (notice.isBookmarked
                        ? Assets.icons.v5.bookmark
                        : Assets.icons.v5.bookmarkEmpty)
                    .svg(
                      width: 26,
                      height: 26,
                      colorFilter: ColorFilter.mode(
                        notice.isBookmarked ? V5.orange500 : V5.gray900,
                        BlendMode.srcIn,
                      ),
                    ),
            text: context.t.v5.bookmark,
            selected: notice.isBookmarked,
            action: true,
            onPressed: () => _bookmark(context),
          ),
          _Chip(
            identifier: 'notice.detail.share',
            icon: Assets.icons.v5.detailShare.svg(),
            text: labels.share,
            action: true,
            onPressed: () {
              AnalyticsRepository.click(
                AnalyticsEvent.noticeShare(notice.id, PageSource.detail),
              );
              context.read<ShareCubit>().share(notice);
            },
          ),
          _Chip(
            identifier: 'notice.detail.copy',
            icon: Assets.icons.v5.link.svg(),
            text: labels.copy,
            action: true,
            onPressed: () async {
              AnalyticsRepository.click(AnalyticsEvent.noticeCopy(notice.id));
              final copied = await context.read<CopyLinkCubit>().copyLink(
                notice,
              );
              if (copied && context.mounted) context.showToast(labels.copied);
            },
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.identifier,
    required this.icon,
    required this.text,
    required this.onPressed,
    this.selected,
    this.bold = false,
    this.action = false,
  });
  final String identifier;
  final Widget icon;
  final String text;
  final VoidCallback onPressed;
  final bool? selected;
  final bool bold;
  final bool action;

  @override
  Widget build(BuildContext context) {
    final active = selected == true;
    return Semantics(
      identifier: identifier,
      button: true,
      selected: selected,
      child: ZigglePressable(
        onPressed: onPressed,
        behavior: HitTestBehavior.opaque,
        decoration: BoxDecoration(
          color: active ? V5.orange50 : V5.gray100,
          borderRadius: BorderRadius.circular(25),
          border: active ? Border.all(color: const Color(0x4dff4500)) : null,
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: active ? 12 : 13,
            vertical: action
                ? active
                      ? 6
                      : 7
                : active
                ? 4
                : 5,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 7,
            children: [
              icon,
              Flexible(
                child: Text(
                  text,
                  style: (bold ? V5.label16Semi : V5.label16).copyWith(
                    color: active ? V5.orange500 : V5.gray900,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
