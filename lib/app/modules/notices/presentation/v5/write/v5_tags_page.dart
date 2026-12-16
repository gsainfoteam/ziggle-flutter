import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_lottie.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_write_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/tag_bloc.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

import 'v5_write_widgets.dart';

class V5TagsPage extends StatefulWidget {
  const V5TagsPage({super.key});
  @override
  State<V5TagsPage> createState() => _V5TagsPageState();
}

class _V5TagsPageState extends State<V5TagsPage> {
  final _search = sl<TagBloc>();
  final _input = TextEditingController();
  late final _tags = context.read<NoticeWriteBloc>().state.draft.tags.toList();

  @override
  void dispose() {
    _search.close();
    _input.dispose();
    super.dispose();
  }

  void _changed(String text) {
    _search.add(text.isEmpty ? const TagEvent.reset() : TagEvent.search(text));
    setState(() {});
  }

  void _add(String tag) {
    final name = tag.trim().replaceAll(' ', '_');
    if (name.isEmpty) return;
    if (!_tags.contains(name)) _tags.add(name);
    _input.clear();
    _changed('');
  }

  void _done() {
    final bloc = context.read<NoticeWriteBloc>();
    bloc.add(
      NoticeWriteEvent.replaceDraft(bloc.state.draft.copyWith(tags: _tags)),
    );
    context.maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final icons = Assets.icons.v5;
    final labels = context.t.notice.write;
    final searching = _input.text.isNotEmpty;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 14),
            V5WriteNav(
              title: labels.hashtag.title,
              backLabel: labels.configTitle,
              action: context.t.common.done,
              onAction: _done,
            ),
            const Divider(height: 1, color: V5.gray200),
            Container(
              height: 48,
              margin: const EdgeInsets.fromLTRB(16, 15, 16, 8),
              padding: const EdgeInsets.only(left: 14, right: 8),
              decoration: BoxDecoration(
                color: V5.gray100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                spacing: 8,
                children: [
                  icons.tagHash.svg(),
                  Expanded(
                    child: TextField(
                      autofocus: true,
                      controller: _input,
                      style: V5.body15,
                      cursorColor: V5.orange500,
                      decoration: InputDecoration.collapsed(
                        hintText: labels.hashtag.hint,
                        hintStyle: V5.body15.copyWith(color: V5.gray400),
                      ),
                      onChanged: _changed,
                      onSubmitted: _add,
                    ),
                  ),
                  if (searching)
                    GestureDetector(
                      onTap: () => _add(_input.text),
                      child: Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: V5.gray900,
                        ),
                        child: icons.tagAdd.svg(
                          semanticsLabel: labels.link.add,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: BlocBuilder<TagBloc, TagState>(
                bloc: _search,
                builder: (context, state) {
                  if (searching &&
                      state.maybeWhen(
                        loading: () => true,
                        orElse: () => false,
                      )) {
                    return const Center(child: V5LoadingIndicator());
                  }
                  final items = searching
                      ? state.tags.map((tag) => tag.name).toList()
                      : _tags;
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final name = items[i];
                      return InkWell(
                        onTap: () {
                          if (searching) {
                            _add(name);
                          } else {
                            setState(() => _tags.removeAt(i));
                          }
                        },
                        child: Container(
                          height: 56,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: i == items.length - 1
                              ? null
                              : const BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(color: V5.gray200),
                                  ),
                                ),
                          child: Row(
                            spacing: 12,
                            children: [
                              (searching ? icons.tagResult : icons.tagRemove)
                                  .svg(width: 20, height: 20),
                              Expanded(
                                child: Text(
                                  name,
                                  style: V5.body15,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
