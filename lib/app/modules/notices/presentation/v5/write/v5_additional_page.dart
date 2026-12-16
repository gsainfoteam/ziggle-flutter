import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_write_bloc.dart';
import 'package:ziggle/gen/strings.g.dart';

import 'v5_write_widgets.dart';

class V5AdditionalPage extends StatefulWidget {
  const V5AdditionalPage({super.key});
  @override
  State<V5AdditionalPage> createState() => _V5AdditionalPageState();
}

class _V5AdditionalPageState extends State<V5AdditionalPage> {
  late final _bloc = context.read<NoticeWriteBloc>();
  late final _draft = _bloc.state.draft;
  late final _bilingual = context
      .read<NoticeBloc>()
      .state
      .entity!
      .langs
      .contains(Language.en);
  late final _inputs = {
    for (final lang in [Language.ko, if (_bilingual) Language.en])
      lang: TextEditingController(text: _draft.additionalContent[lang]),
  };
  bool _english = false;

  @override
  void dispose() {
    for (final input in _inputs.values) {
      input.dispose();
    }
    super.dispose();
  }

  void _done() {
    _bloc.add(
      NoticeWriteEvent.addAdditional(
        deadline: _draft.deadline,
        contents: _inputs.map((lang, input) => MapEntry(lang, input.text)),
      ),
    );
    context.maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.v5.compose;
    final valid = _inputs.values.every((input) => input.text.trim().isNotEmpty);
    return Scaffold(
      backgroundColor: V5.gray50,
      body: SafeArea(
        child: Column(
          children: [
            V5WriteNav(
              title: t.additional,
              action: context.t.common.done,
              onAction: valid ? _done : null,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  if (_bilingual) ...[
                    V5LanguageSegment(
                      english: _english,
                      showPlus: _inputs[Language.en]!.text.isEmpty,
                      onChanged: (v) => setState(() => _english = v),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Container(
                    decoration: V5.card,
                    padding: const EdgeInsets.all(16),
                    child: TextField(
                      controller: _inputs[_english ? Language.en : Language.ko],
                      autofocus: true,
                      style: V5.body15,
                      cursorColor: V5.orange500,
                      maxLines: null,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: t.additionalHint,
                        hintStyle: V5.body15.copyWith(color: V5.gray400),
                        isDense: true,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.only(bottom: 140),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
