import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/domain/v5_survey_config.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_toast.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_flame_icon.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_haptics.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/event_type.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/user/data/repositories/v5_survey_repository.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

String _generateSubmissionId() {
  final random = math.Random.secure();
  final buffer = StringBuffer();
  for (var i = 0; i < 16; i++) {
    buffer.write(random.nextInt(16).toRadixString(16));
  }
  return buffer.toString();
}

void _logEvent(EventType type, AnalyticsEvent event) {
  sl.maybeGet<AnalyticsRepository>()?.logEvent(type, event);
}

class V5SurveySession {
  V5SurveySession({
    required this.survey,
    required this.entry,
    required this.submissionId,
    required this.v5Days,
    required this.currentQuestion,
  });

  final V5SurveyType survey;
  final V5SurveyEntry entry;
  final String submissionId;
  final int v5Days;
  V5SurveyQuestion currentQuestion;
  bool completed = false;
}

/// Opens the v5_home or v5_write feedback bottom sheet.
///
/// If [entry] is [V5SurveyEntry.profile] and the user has already completed
/// [survey], comparison questions are skipped and the overall opinion screen
/// is shown directly without a progress bar.
Future<void> showV5FeedbackSurveySheet(
  BuildContext context, {
  required V5SurveyType survey,
  required V5SurveyEntry entry,
  @visibleForTesting bool? forceOldFirst,
  @visibleForTesting String? submissionIdOverride,
}) async {
  assert(survey == V5SurveyType.home || survey == V5SurveyType.write);
  final repo = sl.maybeGet<V5SurveyRepository>();
  final skipComparisons =
      entry == V5SurveyEntry.profile && (repo?.isCompleted(survey) ?? false);
  final submissionId = submissionIdOverride ?? _generateSubmissionId();
  final v5Days = repo?.v5Days() ?? 0;
  final oldFirst = forceOldFirst ?? math.Random().nextBool();
  final initialQuestion = skipComparisons
      ? V5SurveyQuestion.overall
      : (survey == V5SurveyType.home
            ? V5SurveyQuestion.feed
            : V5SurveyQuestion.compose);

  final session = V5SurveySession(
    survey: survey,
    entry: entry,
    submissionId: submissionId,
    v5Days: v5Days,
    currentQuestion: initialQuestion,
  );

  _logEvent(
    EventType.action,
    AnalyticsEvent.surveyStarted(
      survey: survey.code,
      entry: entry.code,
      v5Days: v5Days,
      submissionId: submissionId,
    ),
  );

  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x66000000),
    elevation: 0,
    builder: (_) => V5FeedbackSurveySheet(
      survey: survey,
      entry: entry,
      oldFirst: oldFirst,
      skipComparisons: skipComparisons,
      session: session,
    ),
  );

  if (!session.completed) {
    _logEvent(
      EventType.action,
      AnalyticsEvent.surveyClosed(
        survey: survey.code,
        entry: entry.code,
        question: session.currentQuestion.code,
        submissionId: submissionId,
      ),
    );
    if (entry == V5SurveyEntry.banner && repo != null) {
      try {
        await repo.recordBannerDismissed(survey);
      } catch (_) {}
    }
  }
}

/// Opens the one-time v5_revert survey bottom sheet after switching back to
/// legacy UI from the profile screen.
Future<void> showV5RevertSurveySheet(
  BuildContext context, {
  @visibleForTesting String? submissionIdOverride,
}) async {
  final repo = sl.maybeGet<V5SurveyRepository>();
  final submissionId = submissionIdOverride ?? _generateSubmissionId();
  final v5Days = repo?.v5Days() ?? 0;

  if (repo != null) {
    unawaited(repo.markRevertShown().catchError((_) {}));
  }

  final session = V5SurveySession(
    survey: V5SurveyType.revert,
    entry: V5SurveyEntry.revert,
    submissionId: submissionId,
    v5Days: v5Days,
    currentQuestion: V5SurveyQuestion.reason,
  );

  _logEvent(
    EventType.action,
    AnalyticsEvent.surveyStarted(
      survey: V5SurveyType.revert.code,
      entry: V5SurveyEntry.revert.code,
      v5Days: v5Days,
      submissionId: submissionId,
    ),
  );

  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x66000000),
    elevation: 0,
    builder: (_) => V5RevertSurveySheet(session: session),
  );

  if (!session.completed) {
    _logEvent(
      EventType.action,
      AnalyticsEvent.surveyClosed(
        survey: V5SurveyType.revert.code,
        entry: V5SurveyEntry.revert.code,
        question: V5SurveyQuestion.reason.code,
        submissionId: submissionId,
      ),
    );
  }
}

class _ComparisonSpec {
  const _ComparisonSpec({
    required this.question,
    required this.title,
    required this.description,
    required this.reasons,
  });

  final V5SurveyQuestion question;
  final String title;
  final String description;
  final List<(String code, String label)> reasons;

  String get oldImageAsset => 'assets/images/v5_survey/${question.code}_old.png';
  String get newImageAsset => 'assets/images/v5_survey/${question.code}_new.png';
}

class V5FeedbackSurveySheet extends StatefulWidget {
  const V5FeedbackSurveySheet({
    super.key,
    required this.survey,
    required this.entry,
    required this.oldFirst,
    required this.skipComparisons,
    required this.session,
  });

  final V5SurveyType survey;
  final V5SurveyEntry entry;
  final bool oldFirst;
  final bool skipComparisons;
  final V5SurveySession session;

  @override
  State<V5FeedbackSurveySheet> createState() => _V5FeedbackSurveySheetState();
}

class _V5FeedbackSurveySheetState extends State<V5FeedbackSurveySheet> {
  static const _tapGuardDuration = Duration(milliseconds: 180);

  late int _step = widget.skipComparisons ? 3 : 0;
  bool _selectedOld = false;
  final Set<String> _selectedReasons = <String>{};
  V5OverallChoice? _overallChoice;
  final _commentController = TextEditingController();
  final _scrollController = ScrollController();
  bool _done = false;
  bool _saving = false;
  bool _analyticsSent = false;
  bool _transitionLocked = false;
  Timer? _unlockTimer;

  List<_ComparisonSpec> _comparisons(BuildContext context) {
    final s = context.t.v5.survey;
    if (widget.survey == V5SurveyType.home) {
      final h = s.home;
      return [
        _ComparisonSpec(
          question: V5SurveyQuestion.feed,
          title: h.feedTitle,
          description: h.feedDesc,
          reasons: [
            ('photo_small', h.feedReasons.photoSmall),
            ('less_body', h.feedReasons.lessBody),
            ('text_small', h.feedReasons.textSmall),
            ('unfamiliar', h.feedReasons.unfamiliar),
          ],
        ),
        _ComparisonSpec(
          question: V5SurveyQuestion.category,
          title: h.categoryTitle,
          description: h.categoryDesc,
          reasons: [
            ('tab_hidden', h.categoryReasons.tabHidden),
            ('category_missing', h.categoryReasons.categoryMissing),
            ('swipe_hard', h.categoryReasons.swipeHard),
            ('unfamiliar', h.categoryReasons.unfamiliar),
          ],
        ),
        _ComparisonSpec(
          question: V5SurveyQuestion.detailFooter,
          title: h.detailFooterTitle,
          description: h.detailFooterDesc,
          reasons: [
            ('hard_to_find', h.detailFooterReasons.hardToFind),
            ('too_big', h.detailFooterReasons.tooBig),
            ('reaction_hard', h.detailFooterReasons.reactionHard),
            ('unfamiliar', h.detailFooterReasons.unfamiliar),
          ],
        ),
      ];
    }
    final w = s.write;
    return [
      _ComparisonSpec(
        question: V5SurveyQuestion.compose,
        title: w.composeTitle,
        description: w.composeDesc,
        reasons: [
          ('input_small', w.composeReasons.inputSmall),
          ('photo_hard', w.composeReasons.photoHard),
          ('format_hard', w.composeReasons.formatHard),
          ('unfamiliar', w.composeReasons.unfamiliar),
        ],
      ),
      _ComparisonSpec(
        question: V5SurveyQuestion.options,
        title: w.optionsTitle,
        description: w.optionsDesc,
        reasons: [
          ('deadline_hard', w.optionsReasons.deadlineHard),
          ('tag_hard', w.optionsReasons.tagHard),
          ('cluttered', w.optionsReasons.cluttered),
          ('unfamiliar', w.optionsReasons.unfamiliar),
        ],
      ),
      _ComparisonSpec(
        question: V5SurveyQuestion.confirm,
        title: w.confirmTitle,
        description: w.confirmDesc,
        reasons: [
          ('too_much', w.confirmReasons.tooMuch),
          ('check_hard', w.confirmReasons.checkHard),
          ('summary_short', w.confirmReasons.summaryShort),
          ('unfamiliar', w.confirmReasons.unfamiliar),
        ],
      ),
    ];
  }

  void _lockBriefly() {
    _transitionLocked = true;
    _unlockTimer?.cancel();
    _unlockTimer = Timer(_tapGuardDuration, () {
      if (mounted) _transitionLocked = false;
    });
  }

  void _onSelectComparisonChoice(
    _ComparisonSpec spec,
    V5CompareChoice choice,
  ) {
    if (_transitionLocked || _done || _step >= 3) return;
    V5Haptics.selection();

    if (choice == V5CompareChoice.oldUi) {
      if (_selectedOld) return;
      setState(() {
        _selectedOld = true;
        _selectedReasons.clear();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      });
      return;
    }

    _lockBriefly();
    _logEvent(
      EventType.action,
      AnalyticsEvent.surveyAnswered(
        survey: widget.survey.code,
        entry: widget.entry.code,
        question: spec.question.code,
        choice: choice.code,
        oldFirst: widget.oldFirst,
        v5Days: widget.session.v5Days,
        submissionId: widget.session.submissionId,
      ),
    );
    _advanceFromComparison();
  }

  void _onConfirmOldChoice(_ComparisonSpec spec) {
    if (_transitionLocked || _done || _step >= 3 || !_selectedOld) return;
    V5Haptics.selection();
    _lockBriefly();
    final orderedReasons = [
      for (final (code, _) in spec.reasons)
        if (_selectedReasons.contains(code)) code,
    ];
    _logEvent(
      EventType.action,
      AnalyticsEvent.surveyAnswered(
        survey: widget.survey.code,
        entry: widget.entry.code,
        question: spec.question.code,
        choice: V5CompareChoice.oldUi.code,
        reasons: orderedReasons.isEmpty ? null : orderedReasons,
        oldFirst: widget.oldFirst,
        v5Days: widget.session.v5Days,
        submissionId: widget.session.submissionId,
      ),
    );
    _advanceFromComparison();
  }

  void _advanceFromComparison() {
    final nextStep = _step + 1;
    final comparisons = _comparisons(context);
    widget.session.currentQuestion = nextStep < comparisons.length
        ? comparisons[nextStep].question
        : V5SurveyQuestion.overall;
    setState(() {
      _step = nextStep;
      _selectedOld = false;
      _selectedReasons.clear();
    });
    if (_scrollController.hasClients && _scrollController.offset > 0) {
      _scrollController.jumpTo(0);
    }
  }

  Future<void> _onSubmitOverall() async {
    final choice = _overallChoice;
    if (choice == null || _done || _saving || _transitionLocked) return;
    setState(() => _saving = true);

    if (!_analyticsSent) {
      final comment = V5SurveyPolicy.normalizeComment(_commentController.text);
      _logEvent(
        EventType.action,
        AnalyticsEvent.surveyAnswered(
          survey: widget.survey.code,
          entry: widget.entry.code,
          question: V5SurveyQuestion.overall.code,
          choice: choice.code,
          comment: comment,
          v5Days: widget.session.v5Days,
          submissionId: widget.session.submissionId,
        ),
      );
      _logEvent(
        EventType.action,
        AnalyticsEvent.surveyCompleted(
          survey: widget.survey.code,
          entry: widget.entry.code,
          v5Days: widget.session.v5Days,
          submissionId: widget.session.submissionId,
        ),
      );
      _analyticsSent = true;
      widget.session.completed = true;
    }

    final repo = sl.maybeGet<V5SurveyRepository>();
    if (repo != null) {
      try {
        await repo.recordSurveyCompleted(widget.survey);
      } catch (_) {
        if (!mounted) return;
        V5Haptics.error();
        setState(() => _saving = false);
        V5Toast.show(context, message: context.t.v5.saveFailed);
        return;
      }
    }

    if (!mounted) return;
    V5Haptics.success();
    setState(() {
      _saving = false;
      _done = true;
    });
  }

  @override
  void dispose() {
    _unlockTimer?.cancel();
    _commentController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.t.v5.survey;
    final comparisons = _comparisons(context);
    final isHome = widget.survey == V5SurveyType.home;

    return _SurveySheetFrame(
      scrollController: _scrollController,
      child: AnimatedSwitcher(
        duration: _tapGuardDuration,
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        child: KeyedSubtree(
          key: ValueKey(_done ? 'done' : 'step-$_step'),
          child: _done
              ? _SurveyCompletionView(
                  title: s.doneTitle,
                  description: isHome ? s.home.doneDesc : s.write.doneDesc,
                  closeLabel: s.close,
                  onClose: () => Navigator.of(context).pop(),
                )
              : _step < 3
              ? _buildComparisonStep(context, comparisons[_step])
              : _buildOverallStep(context),
        ),
      ),
    );
  }

  Widget _buildComparisonStep(BuildContext context, _ComparisonSpec spec) {
    final s = context.t.v5.survey;
    final oldCard = _ComparisonCard(
      label: s.oldUi,
      imageAsset: spec.oldImageAsset,
      selected: _selectedOld,
      onTap: () => _onSelectComparisonChoice(spec, V5CompareChoice.oldUi),
    );
    final newCard = _ComparisonCard(
      label: s.newUi,
      imageAsset: spec.newImageAsset,
      selected: false,
      onTap: () => _onSelectComparisonChoice(spec, V5CompareChoice.newUi),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 18,
      children: [
        _SurveyHeaderRow(
          stepIndex: _step,
          totalSteps: 4,
          showProgress: !widget.skipComparisons,
          closeLabel: s.close,
          onClose: () => Navigator.of(context).pop(),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Text(spec.title, style: V5.title20),
            Text(
              spec.description,
              style: V5.label14.copyWith(
                fontWeight: FontWeight.w400,
                color: V5.gray600,
              ),
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(
              spacing: 11,
              children: [
                Expanded(child: widget.oldFirst ? oldCard : newCard),
                Expanded(child: widget.oldFirst ? newCard : oldCard),
              ],
            ),
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: _NeutralOptionButton(
                    label: s.same,
                    onTap: () =>
                        _onSelectComparisonChoice(spec, V5CompareChoice.same),
                  ),
                ),
                Expanded(
                  child: _NeutralOptionButton(
                    label: s.unsure,
                    onTap: () =>
                        _onSelectComparisonChoice(spec, V5CompareChoice.unsure),
                  ),
                ),
              ],
            ),
          ],
        ),
        if (_selectedOld) ...[
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Text(s.oldDislikePrompt, style: V5.label14Bold),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (code, label) in spec.reasons)
                    _ReasonChip(
                      label: label,
                      selected: _selectedReasons.contains(code),
                      onTap: () {
                        V5Haptics.selection();
                        setState(() {
                          if (!_selectedReasons.add(code)) {
                            _selectedReasons.remove(code);
                          }
                        });
                      },
                    ),
                ],
              ),
            ],
          ),
          V5Button(
            label: s.next,
            size: V5ButtonSize.large,
            onPressed: () => _onConfirmOldChoice(spec),
          ),
        ],
      ],
    );
  }

  Widget _buildOverallStep(BuildContext context) {
    final s = context.t.v5.survey;
    final isHome = widget.survey == V5SurveyType.home;
    final title = isHome ? s.home.overallTitle : s.write.overallTitle;
    final placeholder = isHome
        ? s.home.commentPlaceholder
        : s.write.commentPlaceholder;
    final options = [
      (
        V5OverallChoice.keepNew,
        isHome ? s.home.keepNew : s.write.keepNew,
      ),
      (
        V5OverallChoice.newIfImproved,
        isHome ? s.home.newIfImproved : s.write.newIfImproved,
      ),
      (
        V5OverallChoice.backToOld,
        isHome ? s.home.backToOld : s.write.backToOld,
      ),
    ];

    final inputsLocked = _saving || _analyticsSent;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 18,
      children: [
        _SurveyHeaderRow(
          stepIndex: 3,
          totalSteps: 4,
          showProgress: !widget.skipComparisons,
          closeLabel: s.close,
          onClose: () => Navigator.of(context).pop(),
        ),
        Text(title, style: V5.title20),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            for (final (choice, label) in options)
              _OverallChoiceTile(
                label: label,
                selected: _overallChoice == choice,
                onTap: inputsLocked
                    ? null
                    : () {
                        V5Haptics.selection();
                        setState(() => _overallChoice = choice);
                      },
              ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text(s.commentLabel, style: V5.label14Bold),
            Container(
              constraints: const BoxConstraints(minHeight: 84),
              decoration: BoxDecoration(
                color: V5.gray100,
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: TextField(
                controller: _commentController,
                readOnly: inputsLocked,
                maxLength: V5SurveyConfig.maxCommentLength,
                maxLines: 3,
                minLines: 2,
                buildCounter:
                    (
                      _, {
                      required currentLength,
                      required isFocused,
                      required maxLength,
                    }) => null,
                style: V5.label14,
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: placeholder,
                  hintStyle: V5.label14.copyWith(
                    fontWeight: FontWeight.w400,
                    color: V5.gray400,
                  ),
                ),
              ),
            ),
          ],
        ),
        V5Button(
          label: s.submit,
          size: V5ButtonSize.large,
          loading: _saving,
          onPressed: _overallChoice != null && !_saving
              ? _onSubmitOverall
              : null,
        ),
      ],
    );
  }
}

class V5RevertSurveySheet extends StatefulWidget {
  const V5RevertSurveySheet({super.key, required this.session});

  final V5SurveySession session;

  @override
  State<V5RevertSurveySheet> createState() => _V5RevertSurveySheetState();
}

class _V5RevertSurveySheetState extends State<V5RevertSurveySheet> {
  final Set<String> _selectedReasons = <String>{};
  bool _done = false;
  bool _submitting = false;
  bool _analyticsSent = false;

  Future<void> _onSubmit(List<(String code, String label)> allReasons) async {
    if (_selectedReasons.isEmpty || _submitting || _done) return;
    setState(() => _submitting = true);

    if (!_analyticsSent) {
      final orderedReasons = [
        for (final (code, _) in allReasons)
          if (_selectedReasons.contains(code)) code,
      ];
      _logEvent(
        EventType.action,
        AnalyticsEvent.surveyAnswered(
          survey: V5SurveyType.revert.code,
          entry: V5SurveyEntry.revert.code,
          question: V5SurveyQuestion.reason.code,
          choice: 'submitted',
          reasons: orderedReasons,
          v5Days: widget.session.v5Days,
          submissionId: widget.session.submissionId,
        ),
      );
      _logEvent(
        EventType.action,
        AnalyticsEvent.surveyCompleted(
          survey: V5SurveyType.revert.code,
          entry: V5SurveyEntry.revert.code,
          v5Days: widget.session.v5Days,
          submissionId: widget.session.submissionId,
        ),
      );
      _analyticsSent = true;
      widget.session.completed = true;
    }

    final repo = sl.maybeGet<V5SurveyRepository>();
    if (repo != null) {
      try {
        await repo.recordSurveyCompleted(V5SurveyType.revert);
      } catch (_) {
        if (!mounted) return;
        V5Haptics.error();
        setState(() => _submitting = false);
        V5Toast.show(context, message: context.t.v5.saveFailed);
        return;
      }
    }

    if (!mounted) return;
    V5Haptics.success();
    setState(() {
      _submitting = false;
      _done = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.t.v5.survey;
    final r = s.revert;
    final reasons = [
      ('hard_to_read', r.reasons.hardToRead),
      ('menu_missing', r.reasons.menuMissing),
      ('slow', r.reasons.slow),
      ('bug', r.reasons.bug),
      ('familiar', r.reasons.familiar),
      ('just_comparing', r.reasons.justComparing),
    ];

    return _SurveySheetFrame(
      child: _done
          ? _SurveyCompletionView(
              title: s.doneTitle,
              closeLabel: s.close,
              onClose: () => Navigator.of(context).pop(),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 18,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        r.badge,
                        style: V5.label14Bold.copyWith(color: V5.orange500),
                      ),
                    ),
                    _SheetCloseButton(
                      label: s.close,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 6,
                  children: [
                    Text(r.title, style: V5.title20),
                    Text(
                      r.desc,
                      style: V5.label14.copyWith(
                        fontWeight: FontWeight.w400,
                        color: V5.gray600,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (code, label) in reasons)
                      _ReasonChip(
                        label: label,
                        selected: _selectedReasons.contains(code),
                        onTap: _submitting || _analyticsSent
                            ? null
                            : () {
                                V5Haptics.selection();
                                setState(() {
                                  if (!_selectedReasons.add(code)) {
                                    _selectedReasons.remove(code);
                                  }
                                });
                              },
                      ),
                  ],
                ),
                V5Button(
                  label: s.submit,
                  size: V5ButtonSize.large,
                  loading: _submitting,
                  onPressed: _selectedReasons.isNotEmpty && !_submitting
                      ? () => _onSubmit(reasons)
                      : null,
                ),
              ],
            ),
    );
  }
}

class _SurveySheetFrame extends StatelessWidget {
  const _SurveySheetFrame({required this.child, this.scrollController});

  final Widget child;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final bottomSafe = math.max(34.0, MediaQuery.paddingOf(context).bottom);
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.92;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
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
                child: SingleChildScrollView(
                  controller: scrollController,
                  physics: const ClampingScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(20, 10, 20, bottomSafe),
                  child: child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SurveyHeaderRow extends StatelessWidget {
  const _SurveyHeaderRow({
    required this.stepIndex,
    required this.totalSteps,
    required this.showProgress,
    required this.closeLabel,
    required this.onClose,
  });

  final int stepIndex;
  final int totalSteps;
  final bool showProgress;
  final String closeLabel;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (showProgress)
          Expanded(
            child: Semantics(
              label: '${stepIndex + 1} / $totalSteps',
              child: Row(
                children: [
                  for (var i = 0; i < totalSteps; i++) ...[
                    if (i > 0) const SizedBox(width: 4),
                    Container(
                      width: 24,
                      height: 4,
                      decoration: BoxDecoration(
                        color: i <= stepIndex ? V5.gray900 : V5.gray200,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '${stepIndex + 1} / $totalSteps',
                      style: V5.caption12.copyWith(color: V5.gray500),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          const Spacer(),
        _SheetCloseButton(label: closeLabel, onTap: onClose),
      ],
    );
  }
}

class _SheetCloseButton extends StatelessWidget {
  const _SheetCloseButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Align(
            alignment: Alignment.centerRight,
            child: Assets.icons.v5.close.svg(
              width: 20,
              height: 20,
              colorFilter: const ColorFilter.mode(V5.gray500, BlendMode.srcIn),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComparisonCard extends StatelessWidget {
  const _ComparisonCard({
    required this.label,
    required this.imageAsset,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String imageAsset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected ? V5.gray50 : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? V5.gray900 : V5.gray200,
              width: selected ? 2 : 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: AspectRatio(
                    aspectRatio: 155 / 290,
                    child: Image.asset(
                      imageAsset,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const ColoredBox(color: V5.gray100),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 6,
                  children: [
                    _RadioDot(selected: selected),
                    Flexible(
                      child: Text(
                        label,
                        style: V5.label14Bold,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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

class _RadioDot extends StatelessWidget {
  const _RadioDot({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(
          color: selected ? V5.gray900 : V5.gray300,
          width: selected ? 5 : 1.5,
        ),
      ),
    );
  }
}

class _NeutralOptionButton extends StatelessWidget {
  const _NeutralOptionButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 45),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: V5.gray200),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Center(
                child: Text(
                  label,
                  style: V5.label14,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReasonChip extends StatelessWidget {
  const _ReasonChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 39),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: selected ? V5.gray900 : Colors.white,
              borderRadius: BorderRadius.circular(100),
              border: selected ? null : Border.all(color: V5.gray200),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      style: V5.label14.copyWith(
                        color: selected ? Colors.white : V5.gray900,
                      ),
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

class _OverallChoiceTile extends StatelessWidget {
  const _OverallChoiceTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: selected ? V5.gray50 : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? V5.gray900 : V5.gray200,
                width: selected ? 2 : 1,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                spacing: 10,
                children: [
                  _RadioDot(selected: selected),
                  Expanded(
                    child: Text(
                      label,
                      style: selected ? V5.label14Bold : V5.label14,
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

class _SurveyCompletionView extends StatelessWidget {
  const _SurveyCompletionView({
    required this.title,
    this.description,
    required this.closeLabel,
    required this.onClose,
  });

  final String title;
  final String? description;
  final String closeLabel;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 18,
      children: [
        const SizedBox(height: 4),
        const Center(child: V5FlameIcon(active: true, size: 30)),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Text(title, style: V5.title20, textAlign: TextAlign.center),
            if (description != null)
              Text(
                description!,
                style: V5.label14.copyWith(
                  fontWeight: FontWeight.w400,
                  color: V5.gray600,
                ),
                textAlign: TextAlign.center,
              ),
          ],
        ),
        V5Button(
          label: closeLabel,
          size: V5ButtonSize.large,
          onPressed: onClose,
        ),
      ],
    );
  }
}
