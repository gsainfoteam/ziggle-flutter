import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_write_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/functions/preview_text.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

import '../v5_detail_page.dart';
import '../v5_notice_card.dart';
import 'v5_write_widgets.dart';

class V5PreviewPage extends StatelessWidget {
  const V5PreviewPage({super.key, this.editing = false});
  final bool editing;

  NoticeEntity _preview(BuildContext context) {
    final draft = context.read<NoticeWriteBloc>().state.draft;
    if (!editing) {
      final user = UserBloc.userOrNull(context)!;
      return NoticeEntity.fromDraft(
        draft: draft,
        user: user,
        authorUuid: user.uuid,
      );
    }
    final notice = context.read<NoticeBloc>().state.entity!;
    // Edits are partial. Retain untranslated fields and the original deadline
    // so the preview can display the before/after values in an update.
    return notice.addDraft(
      draft.copyWith(
        titles: {...notice.titles, ...draft.titles},
        bodies: {...notice.contents, ...draft.bodies},
      ),
    );
  }

  void _feed(BuildContext context, NoticeEntity notice, DateTime? deadline) {
    final t = context.t.v5.compose;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: V5.gray50,
      barrierColor: const Color(0x66000000),
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          max(34, MediaQuery.paddingOf(context).bottom),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 5,
                decoration: BoxDecoration(
                  color: V5.gray300,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            V5SheetHeader(title: t.cardPreview, subtitle: t.cardHint),
            Flexible(
              child: SingleChildScrollView(
                child: V5NoticeCard.preview(
                  notice: notice,
                  deadline: deadline,
                  body: previewText(notice.contents.current),
                ),
              ),
            ),
            V5Button(
              label: t.close,
              style: V5ButtonStyle.outline,
              onPressed: () =>
                  Navigator.of(context, rootNavigator: true).pop(),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final notice = _preview(context);
    final deadline =
        context.read<NoticeWriteBloc>().state.draft.deadline ??
        notice.currentDeadline;
    final labels = context.t.notice;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 14),
            V5WriteNav(
              title: labels.write.preview,
              height: 44,
              backLabel: editing ? labels.edit.title : labels.write.configTitle,
              trailing: GestureDetector(
                onTap: () => _feed(context, notice, deadline),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
                  decoration: BoxDecoration(
                    color: V5.gray100,
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      Assets.icons.v5.previewGrid.svg(),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            context.t.v5.compose.feedCard,
                            style: V5.caption13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: V5DetailContent(
                notice: notice,
                preview: true,
                isDraftPreview: !editing,
                deadline: deadline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
