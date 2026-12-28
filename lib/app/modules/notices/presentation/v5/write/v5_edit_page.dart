import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_dialog.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_haptics.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_lottie.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_write_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/extensions/publish_issue.dart';
import 'package:ziggle/app/modules/user/presentation/v5/v5_menu.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

import 'v5_deadline_sheet.dart';
import 'v5_edit_timer.dart';
import 'v5_write_widgets.dart';

class V5EditPage extends StatelessWidget {
  const V5EditPage({super.key});

  Future<void> _deadline(BuildContext context, DateTime previous) async {
    final bloc = context.read<NoticeWriteBloc>();
    final draft = bloc.state.draft;
    final date = await showV5DeadlineSheet(
      context,
      initial: draft.deadline ?? previous,
      isEdit: true,
    );
    if (date == null || !context.mounted) return;
    final changed = !previous
        .copyWith(second: 0, millisecond: 0, microsecond: 0)
        .isAtSameMomentAs(date);
    // A deadline change uses the same additional-content endpoint as an update.
    final contents = draft.additionalContent;
    bloc.add(
      NoticeWriteEvent.addAdditional(
        deadline: changed ? date : null,
        contents: contents[Language.ko]?.isNotEmpty == true
            ? contents
            : changed
            ? {Language.ko: ''}
            : {},
      ),
    );
  }

  void _publish(BuildContext context, NoticeEntity notice) {
    final bloc = context.read<NoticeWriteBloc>();
    if (notice.isPublished &&
        bloc.state.draft.bodies.containsKey(Language.ko)) {
      final draft = bloc.state.draft;
      final titles = {...draft.titles}..remove(Language.ko);
      final bodies = {...draft.bodies}..remove(Language.ko);
      if (draft.aiTranslated) {
        titles.remove(Language.en);
        bodies.remove(Language.en);
      }
      bloc.add(
        NoticeWriteEvent.replaceDraft(
          draft.copyWith(
            titles: titles,
            bodies: bodies,
            aiTranslated: false,
          ),
        ),
      );
      final t = context.t.v5.compose;
      V5Dialog(
        title: t.cannotEdit,
        description: t.expiredHint,
        confirmLabel: t.ok,
        alert: true,
      ).show(context);
      return;
    }
    bloc.add(NoticeWriteEvent.publish(notice));
  }

  @override
  Widget build(BuildContext context) {
    final read = context.watch<NoticeBloc>().state;
    final notice = read.entity;
    final state = context.watch<NoticeWriteBloc>().state;
    final t = context.t.v5.compose;
    final icons = Assets.icons.v5;
    final editing = context.t.notice.edit;
    final ready = read.isFull && !state.isLoading;
    final failed = read.isFullFailed;
    final due = notice?.currentDeadline;
    final changed = state.draft.deadline;
    return BlocListener<NoticeWriteBloc, NoticeWriteState>(
      listener: (context, state) => state.mapOrNull<void>(
        done: (value) {
          V5Haptics.success();
          context.read<NoticeBloc>().add(NoticeEvent.edited(value.notice));
          context.showPublishIssue(value.issue);
          context.maybePop();
        },
        error: (value) {
          V5Haptics.error();
          context.showToast(value.error, statusCode: value.statusCode);
        },
      ),
      child: PopScope(
        canPop: !state.isLoading,
        child: Scaffold(
          backgroundColor: V5.gray50,
          bottomNavigationBar: V5WriteBar(
            label: context.t.notice.write.publish,
            loading: state.isLoading,
            onPreview: ready
                ? () => const NoticeEditPreviewRoute().push(context)
                : null,
            onPublish: ready && notice != null && state.hasChanging
                ? () => _publish(context, notice)
                : null,
          ),
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                V5WriteNav(title: editing.title),
                if (notice == null)
                  const Expanded(child: Center(child: V5LoadingIndicator()))
                else if (failed)
                  Expanded(
                    child: Center(
                      child: TextButton(
                        onPressed: () => context.read<NoticeBloc>().add(
                          const NoticeEvent.getFull(),
                        ),
                        child: Text(context.t.v5.retry),
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      children: [
                        V5MenuCard(
                          rows: [
                            V5EditTimer.menu(
                              deadline: notice.publishedAt,
                              builder: (remaining) => _BodyRow(
                                remaining: remaining,
                                onTap: ready && remaining != null
                                    ? () => NoticeEditBodyRoute().push(context)
                                    : null,
                              ),
                            ),
                            if (!notice.langs.contains(Language.en))
                              V5MenuRow(
                                icon: icons.editEnglish,
                                title: t.addEnglish,
                                trailing: const V5Chevron(),
                                onTap: ready
                                    ? () =>
                                          NoticeEditBodyRoute(showEnglish: true)
                                              .push(context)
                                    : null,
                              ),
                            V5MenuRow(
                              icon: icons.editAdditional,
                              title: t.additional,
                              trailing: const V5Chevron(),
                              onTap: ready
                                  ? () => const WriteAdditionalNoticeRoute()
                                        .push(context)
                                  : null,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        V5MenuCard(
                          rows: [
                            Column(
                              children: [
                                V5MenuRow(
                                  icon: icons.editDate,
                                  title: t.due,
                                  trailing: Flexible(
                                    flex: 2,
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      spacing: 12,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            due == null
                                                ? t.none
                                                : v5Date(
                                                    context,
                                                    changed ?? due,
                                                  ),
                                            style: V5.label14.copyWith(
                                              color: V5.gray600,
                                            ),
                                          ),
                                        ),
                                        if (due != null) const V5Chevron(),
                                      ],
                                    ),
                                  ),
                                  onTap: ready && due != null
                                      ? () => _deadline(context, due)
                                      : null,
                                ),
                                if (changed != null && due != null)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      50,
                                      0,
                                      16,
                                      14,
                                    ),
                                    child: Row(
                                      spacing: 6,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            v5Date(context, due),
                                            style: V5.caption13.copyWith(
                                              color: V5.gray400,
                                              decoration:
                                                  TextDecoration.lineThrough,
                                            ),
                                          ),
                                        ),
                                        icons.changed.svg(),
                                        Flexible(
                                          child: Text(
                                            v5Date(context, changed),
                                            style: V5.label14.copyWith(
                                              color: V5.orange500,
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
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BodyRow extends StatelessWidget {
  const _BodyRow({required this.remaining, required this.onTap});
  final String? remaining;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final t = context.t.v5.compose;
    final expired = remaining == null;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          spacing: 12,
          children: [
            (expired ? Assets.icons.v5.editExpired : Assets.icons.v5.editBody)
                .svg(),
            Expanded(
              child: Column(
                spacing: 2,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.t.notice.edit.editBody,
                    style: V5.label16.copyWith(
                      color: expired ? V5.gray400 : V5.gray900,
                    ),
                  ),
                  Text(
                    expired ? t.expired : t.timeRemaining(time: remaining!),
                    style: V5.caption12.copyWith(
                      color: expired ? V5.gray400 : V5.orange500,
                    ),
                  ),
                ],
              ),
            ),
            if (!expired) const V5Chevron(),
          ],
        ),
      ),
    );
  }
}
