import 'dart:async';
import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_haptics.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_write_draft_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_write_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/extensions/publish_issue.dart';
import 'package:ziggle/app/modules/user/data/repositories/v5_survey_repository.dart';
import 'package:ziggle/app/modules/user/presentation/v5/v5_menu.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

import '../v5_deadline_chip.dart';
import 'v5_deadline_sheet.dart';
import 'v5_write_widgets.dart';

class V5OptionsPage extends StatelessWidget {
  const V5OptionsPage({super.key});

  Future<void> _confirm(
    BuildContext context,
    NoticeWriteDraftEntity draft,
  ) async {
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      barrierColor: const Color(0x66000000),
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => V5PublishConfirmSheet(draft: draft),
    );
    if (confirmed != true || !context.mounted) return;
    final bloc = context.read<NoticeWriteBloc>();
    if (bloc.state.isLoading || !bloc.state.draft.isValid) return;
    bloc.add(const NoticeWriteEvent.publish());
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<NoticeWriteBloc>().state;
    final draft = state.draft;
    final t = context.t.v5.compose;
    final labels = context.t.notice.write;
    final icons = Assets.icons.v5;
    final type = draft.type;
    final deadline = draft.deadline;
    void save(NoticeWriteDraftEntity next) => context
        .read<NoticeWriteBloc>()
        .add(NoticeWriteEvent.replaceDraft(next));
    Future<void> pick() async {
      final date = await showV5DeadlineSheet(context, initial: deadline);
      if (date != null && context.mounted) save(draft.copyWith(deadline: date));
    }

    return BlocListener<NoticeWriteBloc, NoticeWriteState>(
      listener: (context, state) => state.mapOrNull<void>(
        done: (value) {
          V5Haptics.success();
          final survey = sl.maybeGet<V5SurveyRepository>();
          if (survey != null) {
            unawaited(survey.recordPublishedNotice());
          }
          context.router.root.replace(
            SingleNoticeShellRoute(notice: value.notice),
          );
          context.showPublishIssue(value.issue);
        },
        error: (value) {
          V5Haptics.error();
          context.showToast(value.error, statusCode: value.statusCode);
        },
      ),
      child: PopScope(
        canPop: !state.isLoading,
        child: AbsorbPointer(
          absorbing: state.isLoading,
          child: Scaffold(
            backgroundColor: V5.gray50,
            bottomNavigationBar: V5WriteBar(
              label: t.publish,
              loading: state.isLoading,
              onPublish: draft.isValid && !state.isLoading
                  ? () => _confirm(context, draft)
                  : null,
              onPreview: draft.isValid
                  ? () => const NoticeWritePreviewRoute().push(context)
                  : null,
            ),
            body: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  V5WriteNav(
                    title: labels.configTitle,
                    backLabel: context.t.v5.write,
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      children: [
                        _Section(
                          icon: icons.grid,
                          label: labels.category,
                          hint: V5Badge(label: t.requiredLabel),
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final category in NoticeType.writable)
                                  _CategoryChip(
                                    category: category,
                                    selected: category == type,
                                    onTap: () =>
                                        save(draft.copyWith(type: category)),
                                  ),
                              ],
                            ),
                            if (type != null)
                              Text(
                                t.destination(category: type.getName(context)),
                                style: V5.caption12.copyWith(color: V5.gray400),
                              ),
                          ],
                        ),
                        _Section(
                          icon: icons.optionClock,
                          label: t.due,
                          onToggle: () => deadline == null
                              ? pick()
                              : save(draft.copyWith(deadline: null)),
                          trailing: V5Toggle(value: deadline != null),
                          children: [
                            if (deadline != null)
                              _Trigger(
                                onTap: pick,
                                children: [
                                  icons.calendar.svg(),
                                  Expanded(
                                    child: Text(
                                      v5Date(context, deadline),
                                      style: V5.label14,
                                    ),
                                  ),
                                  V5DeadlineChip(deadline),
                                ],
                              ),
                          ],
                        ),
                        _Section(
                          icon: icons.hash,
                          label: t.tags,
                          children: [
                            _Trigger(
                              border: true,
                              onTap: () => const NoticeWriteSelectTagsRoute()
                                  .push(context),
                              children: [
                                Expanded(
                                  child: Text(
                                    labels.hashtag.hint,
                                    style: V5.caption13.copyWith(
                                      color: V5.gray400,
                                    ),
                                  ),
                                ),
                                icons.next.svg(),
                              ],
                            ),
                            if (draft.tags.isNotEmpty)
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final tag in draft.tags)
                                    GestureDetector(
                                      onTap: () => save(
                                        draft.copyWith(
                                          tags: [...draft.tags]..remove(tag),
                                        ),
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.fromLTRB(
                                          8,
                                          4,
                                          6,
                                          4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(
                                            5,
                                          ),
                                          border: Border.all(color: V5.gray200),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          spacing: 4,
                                          children: [
                                            Flexible(
                                              child: Text(
                                                '#$tag',
                                                style: V5.caption13.copyWith(
                                                  color: V5.gray600,
                                                ),
                                              ),
                                            ),
                                            icons.removeTag.svg(
                                              semanticsLabel:
                                                  labels.link.remove,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                          ],
                        ),
                        GestureDetector(
                          onTap: () => context.router.pop(true),
                          child: Container(
                            decoration: V5.card,
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              spacing: 8,
                              children: [
                                icons.english.svg(),
                                Expanded(
                                  child: Text(
                                    t.englishVersion,
                                    style: V5.label14,
                                  ),
                                ),
                                if (draft.aiTranslated) const V5Badge(),
                                Text(
                                  draft.bodies.containsKey(Language.en)
                                      ? t.written
                                      : t.none,
                                  style: V5.caption13.copyWith(
                                    color: V5.gray600,
                                  ),
                                ),
                                icons.next.svg(),
                              ],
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
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.icon,
    required this.label,
    required this.children,
    this.trailing,
    this.hint,
    this.onToggle,
  });
  final SvgGenImage icon;
  final String label;
  final List<Widget> children;
  final Widget? trailing, hint;
  final VoidCallback? onToggle;
  @override
  Widget build(BuildContext context) => Container(
    decoration: V5.card,
    padding: const EdgeInsets.all(16),
    margin: const EdgeInsets.only(bottom: 12),
    child: Column(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onToggle,
          child: Row(
            spacing: 6,
            children: [
              icon.svg(),
              Text(label, style: V5.label14Bold),
              hint ??
                  Text(
                    context.t.v5.compose.optional,
                    style: V5.caption13.copyWith(color: V5.gray400),
                  ),
              const Spacer(),
              ?trailing,
            ],
          ),
        ),
        ...children,
      ],
    ),
  );
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.category,
    required this.selected,
    required this.onTap,
  });
  final NoticeType category;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.fromLTRB(selected ? 10 : 14, 8, 14, 8),
        decoration: BoxDecoration(
          color: selected ? V5.gray900 : Colors.white,
          border: selected ? null : Border.all(color: V5.gray200),
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            if (selected) Assets.icons.v5.categoryCheck.svg(),
            Text(
              category.getName(context),
              style: V5.label14.copyWith(
                color: selected ? Colors.white : V5.gray600,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Trigger extends StatelessWidget {
  const _Trigger({
    required this.children,
    required this.onTap,
    this.border = false,
  });
  final List<Widget> children;
  final VoidCallback onTap;
  final bool border;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      decoration: BoxDecoration(
        color: V5.gray50,
        borderRadius: BorderRadius.circular(12),
        border: border ? Border.all(color: V5.gray200) : null,
      ),
      padding: const EdgeInsets.all(12),
      child: Row(spacing: 8, children: children),
    ),
  );
}

class V5PublishConfirmSheet extends StatefulWidget {
  const V5PublishConfirmSheet({super.key, required this.draft});

  final NoticeWriteDraftEntity draft;

  @override
  State<V5PublishConfirmSheet> createState() => _V5PublishConfirmSheetState();
}

class _V5PublishConfirmSheetState extends State<V5PublishConfirmSheet> {
  final _scrollController = ScrollController();
  Timer? _scrollbarTimer;
  bool _flashScrollbar = false;
  bool _notification = false;
  bool _edit = false;
  bool _urgent = false;

  bool get _allChecked => _notification && _edit && _urgent;

  @override
  void initState() {
    super.initState();
    AnalyticsRepository.pageView(const AnalyticsEvent.writeConfigPublish());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      if (_scrollController.position.maxScrollExtent <= 0) return;
      setState(() => _flashScrollbar = true);
      _scrollbarTimer = Timer(const Duration(milliseconds: 1100), () {
        if (mounted) setState(() => _flashScrollbar = false);
      });
    });
  }

  @override
  void dispose() {
    _scrollbarTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _toggle(String type, bool next, VoidCallback update) {
    V5Haptics.selection();
    AnalyticsRepository.click(
      AnalyticsEvent.writeConfigPublishAgree(next ? 'on' : 'off', type),
    );
    setState(update);
  }

  void _upload() {
    if (!_allChecked) return;
    AnalyticsRepository.click(const AnalyticsEvent.writeConfigPublishUpload());
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    final t = context.t.v5.compose;
    final consent = context.t.notice.write.consent;
    final due = draft.deadline;
    final days = due?.difference(DateTime.now()).inDays;
    final date = due == null
        ? t.none
        : '${v5Date(context, due)} · ${due.isBefore(DateTime.now())
              ? context.t.notice.dDay.overdue
              : days == 0
              ? 'D-Day'
              : 'D-$days'}';
    final english = draft.bodies.containsKey(Language.en);
    final media = MediaQuery.of(context);
    final bottomPadding = math.max(34.0, media.padding.bottom);
    final topClearance = media.viewPadding.top > 0
        ? media.viewPadding.top + 3.0
        : 24.0;
    final maxHeight = math.max(240.0, media.size.height - topClearance);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 8),
            child: Center(
              child: Container(
                width: 36,
                height: 5,
                decoration: BoxDecoration(
                  color: V5.gray300,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
          Flexible(
            child: RawScrollbar(
              controller: _scrollController,
              thumbVisibility: _flashScrollbar,
              thickness: 3,
              radius: const Radius.circular(1.5),
              mainAxisMargin: 6,
              crossAxisMargin: 4,
              thumbColor: V5.gray400.withValues(alpha: 0.7),
              child: SingleChildScrollView(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(t.publishPrompt, style: V5.title20),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: V5.gray50,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Column(
                        spacing: 12,
                        children: [
                          for (final (label, value, ai) in [
                            (
                              context.t.notice.write.category,
                              draft.type!.getName(context),
                              false,
                            ),
                            (t.due, date, false),
                            (
                              t.language,
                              english ? '한국어 · English' : '한국어',
                              draft.aiTranslated,
                            ),
                            (
                              t.tags,
                              draft.tags.isEmpty
                                  ? t.none
                                  : draft.tags.map((v) => '#$v').join(' '),
                              false,
                            ),
                          ])
                            Row(
                              spacing: 6,
                              children: [
                                SizedBox(
                                  width: 56,
                                  child: Text(
                                    label,
                                    style: V5.caption13.copyWith(
                                      color: V5.gray500,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      spacing: 6,
                                      children: [
                                        if (ai) const V5Badge(),
                                        Flexible(
                                          child: Text(
                                            value,
                                            style: V5.label14,
                                            textAlign: TextAlign.end,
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
                    const SizedBox(height: 24),
                    Text(
                      consent.title.replaceAll('\n', ' '),
                      style: V5.label14Bold,
                    ),
                    const SizedBox(height: 12),
                    _ConsentCheckCard(
                      identifier: 'write.consent.notification',
                      title: consent.notification.title,
                      description: consent.notification.description,
                      checked: _notification,
                      onTap: () => _toggle(
                        'notification',
                        !_notification,
                        () => _notification = !_notification,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _ConsentCheckCard(
                      identifier: 'write.consent.edit',
                      title: consent.edit.title,
                      description: consent.edit.description,
                      checked: _edit,
                      onTap: () =>
                          _toggle('edit', !_edit, () => _edit = !_edit),
                    ),
                    const SizedBox(height: 12),
                    _ConsentCheckCard(
                      identifier: 'write.consent.urgent',
                      title: consent.urgent.title,
                      description: consent.urgent.description,
                      checked: _urgent,
                      onTap: () =>
                          _toggle('urgent', !_urgent, () => _urgent = !_urgent),
                    ),
                  ],
                ),
              ),
            ),
          ),
          DecoratedBox(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: V5.gray200)),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 12, 20, bottomPadding),
              child: Semantics(
                identifier: 'write.consent.upload',
                child: V5SheetActions(
                  label: t.publish,
                  onConfirm: _allChecked ? _upload : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConsentCheckCard extends StatelessWidget {
  const _ConsentCheckCard({
    required this.identifier,
    required this.title,
    required this.description,
    required this.checked,
    required this.onTap,
  });

  final String identifier;
  final String title;
  final String description;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        identifier: identifier,
        button: true,
        checked: checked,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: V5.gray50,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: checked ? V5.gray900 : Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      border: checked
                          ? null
                          : Border.all(color: V5.gray300, width: 1.5),
                    ),
                    child: checked
                        ? const Icon(
                            Icons.check_rounded,
                            size: 15,
                            color: Colors.white,
                          )
                        : null,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Text(title, style: V5.button15.copyWith(height: 1.4)),
                      Text(
                        description,
                        style: V5.caption13.copyWith(
                          color: V5.gray600,
                          height: 20 / 13,
                        ),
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
