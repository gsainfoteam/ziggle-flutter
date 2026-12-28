import 'dart:async';
import 'dart:io';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_quill/flutter_quill.dart' show Document;
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_lottie.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_write_draft_entity.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/ai_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_write_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/extensions/quill.dart';
import 'package:ziggle/app/modules/notices/presentation/functions/quill.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

import 'v5_edit_timer.dart';
import 'v5_editor.dart';
import 'v5_write_widgets.dart';

enum _English { absent, manual, translated }

class V5ComposePage extends StatefulWidget {
  const V5ComposePage({super.key}) : editing = false, showEnglish = false;
  const V5ComposePage.edit({super.key, required this.showEnglish})
    : editing = true;
  final bool editing;
  final bool showEnglish;
  @override
  State<V5ComposePage> createState() => _V5ComposePageState();
}

class _V5ComposePageState extends State<V5ComposePage> {
  late final _bloc = context.read<NoticeWriteBloc>();
  late final _original = widget.editing
      ? context.read<NoticeBloc>().state.entity!
      : null;
  final _ai = sl<AiBloc>();
  late final Map<Language, V5EditorData> _editors;
  late final List<File> _photos;
  late final String _initialKorean;
  late final bool _hadDraftEnglish;
  late _English _version;
  late bool _english = widget.showEnglish;
  Timer? _koreanExpiry;
  String? _aiSourceHtml;

  V5EditorData get _ko => _editors[Language.ko]!;
  V5EditorData get _en => _editors[Language.en]!;
  V5EditorData get _current => _english ? _en : _ko;
  bool get _hasEnglish => _version != _English.absent;
  bool get _aiDraft => _version == _English.translated;
  bool get _existingEnglish => _original?.langs.contains(Language.en) ?? false;
  bool get _koreanExpired => _original?.isPublished ?? false;
  bool get _removingDraftEnglish =>
      widget.editing &&
      _hadDraftEnglish &&
      !_hasEnglish &&
      (_koreanExpired || _ko.valid);
  bool get _canContinue =>
      !_ai.state.isLoading &&
      (_removingDraftEnglish ||
          (_koreanExpired
              ? !_existingEnglish && _hasEnglish && _en.valid
              : _ko.valid &&
                    ((!_hasEnglish && !widget.showEnglish) || _en.valid)));

  @override
  void initState() {
    super.initState();
    final rawDraft = _bloc.state.draft;
    final discardExpiredAiEnglish =
        _koreanExpired &&
        rawDraft.publishedNoticeId == null &&
        rawDraft.bodies.containsKey(Language.ko) &&
        rawDraft.aiTranslated;
    final draft = discardExpiredAiEnglish
        ? rawDraft.copyWith(
            titles: {...rawDraft.titles}
              ..remove(Language.ko)
              ..remove(Language.en),
            bodies: {...rawDraft.bodies}
              ..remove(Language.ko)
              ..remove(Language.en),
            aiTranslated: false,
          )
        : rawDraft;
    if (discardExpiredAiEnglish) {
      _bloc.add(NoticeWriteEvent.replaceDraft(draft));
    }
    Document document(Language lang) {
      final body =
          (lang == Language.ko && _koreanExpired ? null : draft.bodies[lang]) ??
          _original?.contents[lang];
      return body == null || body.trim().isEmpty
          ? Document()
          : documentFromHtml(body);
    }

    _photos = draft.images.toList();
    _editors = {
      for (final lang in Language.values)
        lang: V5EditorData(
          title: draft.titles[lang] ?? _original?.titles[lang] ?? '',
          body: document(lang),
          readOnly: lang == Language.ko
              ? _original?.isPublished ?? false
              : _existingEnglish,
          onChanged: _changed,
          onFocus: () => setState(() {}),
        ),
    };
    _initialKorean = _ko.body.html;
    _hadDraftEnglish =
        draft.titles.containsKey(Language.en) ||
        draft.bodies.containsKey(Language.en);
    _version = draft.aiTranslated
        ? _English.translated
        : (_existingEnglish || _hadDraftEnglish)
        ? _English.manual
        : _English.absent;
    final original = _original;
    if (original != null && !_existingEnglish && !_koreanExpired) {
      _koreanExpiry = Timer(
        original.publishedAt.difference(DateTime.now()) +
            const Duration(milliseconds: 1),
        () {
          if (!mounted) return;
          final previousHtml = _ko.body.html;
          _ko.bodyFocus.unfocus();
          _ko.body.readOnly = true;
          _ko.body.document = documentFromHtml(
            original.contents[Language.ko] ?? original.contents.current,
          );
          final sourceChanged = previousHtml != _ko.body.html;
          if (sourceChanged && _aiDraft) {
            _version = _English.absent;
            _en.title.clear();
            _en.body.clear();
            _aiSourceHtml = null;
          }
          setState(() {});
        },
      );
    }
  }

  @override
  void dispose() {
    _koreanExpiry?.cancel();
    for (final editor in _editors.values) {
      editor.dispose();
    }
    _ai.close();
    super.dispose();
  }

  NoticeWriteDraftEntity _snapshot() {
    final koHtml = _ko.body.html;
    final includeKo =
        !widget.editing ||
        !_koreanExpired &&
            (_bloc.state.draft.bodies.containsKey(Language.ko) ||
                koHtml != _initialKorean);
    final includeEn = _hasEnglish && !_existingEnglish;
    return _bloc.state.draft.copyWith(
      titles: {
        if (includeKo) Language.ko: _ko.title.text,
        if (includeEn) Language.en: _en.title.text,
      },
      bodies: {
        if (includeKo && !_ko.empty) Language.ko: koHtml,
        if (includeEn && !_en.empty) Language.en: _en.body.html,
      },
      images: List.of(_photos),
      aiTranslated: _aiDraft,
    );
  }

  void _changed() {
    if (!widget.editing) _bloc.add(NoticeWriteEvent.replaceDraft(_snapshot()));
    setState(() {});
  }

  void _select(bool english) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _english = english);
  }

  void _removeEnglish() {
    _version = _English.absent;
    _aiSourceHtml = null;
    _en.title.clear();
    _en.body.clear();
    _select(false);
    _changed();
  }

  Future<void> _next() async {
    if (!_canContinue) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _bloc.add(NoticeWriteEvent.replaceDraft(_snapshot()));
    if (widget.editing) {
      context.maybePop();
      return;
    }
    AnalyticsRepository.click(const AnalyticsEvent.writeConfig());
    final english = await const NoticeWriteConfigRoute().push<bool>(context);
    if (mounted && english == true) _select(true);
  }

  @override
  Widget build(BuildContext context) {
    final labels = context.t.notice.write;
    final editingBody = widget.editing && !widget.showEnglish;
    final t = context.t.v5.compose;
    final original = _original;
    final author =
        original?.group?.name ??
        original?.author.name ??
        _bloc.state.draft.group?.name ??
        UserBloc.userOrNull(context)?.name ??
        '';
    final count = original?.images.length ?? _photos.length;
    return BlocConsumer<AiBloc, AiState>(
      bloc: _ai,
      listener: (context, state) => state.mapOrNull<void>(
        loaded: (value) {
          if (_aiSourceHtml != null && _aiSourceHtml != _ko.body.html) {
            return;
          }
          _version = _English.translated;
          _en.body.html = value.body;
          _changed();
        },
        error: (value) => context.showToast(
          t.translateUnavailable,
          statusCode: value.statusCode,
        ),
      ),
      builder: (context, state) => Scaffold(
        backgroundColor: V5.gray50,
        body: SafeArea(
          child: Column(
            children: [
              V5WriteNav(
                title: widget.showEnglish
                    ? t.addEnglish
                    : editingBody
                    ? context.t.notice.edit.editBody
                    : labels.title,
                action: widget.editing
                    ? context.t.common.done
                    : context.t.common.next,
                onAction: _canContinue ? _next : null,
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        if (editingBody)
                          _existingEnglish
                              ? V5EditTimer(
                                  deadline: original!.publishedAt,
                                  onExpired: () => setState(() {}),
                                )
                              : V5EditTimer.menu(
                                  deadline: original!.publishedAt,
                                  builder: (remaining) =>
                                      _KoreanEditStatus(remaining: remaining),
                                ),
                        V5LanguageSegment(
                          english: _english,
                          showPlus: !_hasEnglish,
                          ai: _aiDraft,
                          onChanged: state.isLoading ? (_) {} : _select,
                        ),
                        if (_english && !_hasEnglish) ...[
                          _EnglishEmpty(
                            loading: state.isLoading,
                            onManual: () =>
                                setState(() => _version = _English.manual),
                            onTranslate: _ko.empty
                                ? null
                                : () {
                                    _aiSourceHtml = _ko.body.html;
                                    _ai.add(
                                      AiEvent.request(
                                        body: _aiSourceHtml!,
                                        lang: Language.en,
                                      ),
                                    );
                                  },
                          ),
                          if (count > 0)
                            Container(
                              decoration: BoxDecoration(
                                color: V5.gray100,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              child: Row(
                                spacing: 6,
                                children: [
                                  Assets.icons.v5.sharedPhoto.svg(),
                                  Expanded(
                                    child: Text(
                                      t.sharedPhotos(count: count),
                                      style: V5.caption13.copyWith(
                                        color: V5.gray600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ] else ...[
                          if (_english && _aiDraft)
                            _AiBanner(onCancel: _removeEnglish),
                          V5Editor(
                            key: ValueKey(_english),
                            data: _current,
                            author: author,
                            english: _english,
                            editing: widget.editing,
                            photos: _photos,
                            originalImages: original?.images,
                            onPhotosChanged: _changed,
                          ),
                        ],
                        if (_english &&
                            !_existingEnglish &&
                            !_aiDraft &&
                            !state.isLoading)
                          Center(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _removeEnglish,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2,
                                ),
                                child: Text(
                                  t.removeEnglish,
                                  style: V5.caption13.copyWith(
                                    color: V5.gray500,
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
              if (_current.bodyFocus.hasFocus && !_current.body.readOnly)
                V5FormatBar(controller: _current.body),
            ],
          ),
        ),
      ),
    );
  }
}

class _KoreanEditStatus extends StatelessWidget {
  const _KoreanEditStatus({required this.remaining});

  final String? remaining;

  @override
  Widget build(BuildContext context) {
    final t = context.t.v5.compose;
    final time = remaining;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: time == null ? V5.gray100 : V5.orange50,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        spacing: 8,
        children: [
          (time == null
                  ? Assets.icons.v5.optionClock
                  : Assets.icons.v5.editTimer)
              .svg(),
          Expanded(
            child: Text(
              time == null ? t.expired : t.timeLabel,
              style: V5.label14,
            ),
          ),
          if (time != null)
            Text(time, style: V5.label16Semi.copyWith(color: V5.orange500)),
        ],
      ),
    );
  }
}

class _EnglishEmpty extends StatelessWidget {
  const _EnglishEmpty({
    required this.onTranslate,
    required this.onManual,
    required this.loading,
  });
  final VoidCallback? onTranslate;
  final VoidCallback onManual;
  final bool loading;
  @override
  Widget build(BuildContext context) {
    final t = context.t.v5.compose;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 40, 20, 24),
      decoration: V5.card,
      child: Column(
        spacing: 12,
        children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: V5.gray50,
              shape: BoxShape.circle,
            ),
            child: Assets.icons.v5.translate.svg(),
          ),
          Text(
            t.englishPrompt,
            style: V5.label16Semi,
            textAlign: TextAlign.center,
          ),
          Text(
            t.englishHint,
            style: V5.caption13.copyWith(color: V5.gray600),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          if (loading)
            const V5LoadingIndicator()
          else
            SizedBox(
              width: double.infinity,
              child: V5Button(
                label: t.startAi,
                icon: Assets.icons.v5.aiTranslate,
                onPressed: onTranslate,
              ),
            ),
          SizedBox(
            width: double.infinity,
            child: V5Button(
              label: t.manual,
              style: V5ButtonStyle.outline,
              onPressed: loading ? null : onManual,
            ),
          ),
        ],
      ),
    );
  }
}

class _AiBanner extends StatelessWidget {
  const _AiBanner({required this.onCancel});
  final VoidCallback onCancel;
  @override
  Widget build(BuildContext context) {
    final t = context.t.v5.compose;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: V5.orange50,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        spacing: 10,
        children: [
          Assets.icons.v5.stars.svg(),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 1,
              children: [
                Text(t.aiDraft, style: V5.label14Bold),
                Text(
                  t.aiCheck,
                  style: V5.caption12.copyWith(color: V5.gray600),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: onCancel,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(100),
              ),
              padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
              child: Row(
                spacing: 4,
                children: [
                  Assets.icons.v5.cancelAi.svg(),
                  Text(t.cancelAi, style: V5.caption12),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
