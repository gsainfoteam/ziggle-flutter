import 'package:auto_route/auto_route.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:keyboard_actions/keyboard_actions.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/common/presentation/functions/noop.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_app_bar.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_button.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/ai_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_write_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/extensions/quill.dart';
import 'package:ziggle/app/modules/notices/presentation/functions/quill.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/edit_deadline.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/editor.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/language_toggle.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/link_dialog.dart';
import 'package:ziggle/app/values/palette.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

@RoutePage()
class NoticeEditBodyPage extends StatefulWidget {
  const NoticeEditBodyPage({super.key, this.showEnglish = false});

  final bool showEnglish;

  @override
  State<NoticeEditBodyPage> createState() => _NoticeEditBodyPageState();
}

class _NoticeEditBodyPageState extends State<NoticeEditBodyPage>
    with AutoRouteAwareStateMixin<NoticeEditBodyPage> {
  @override
  void didPush() => AnalyticsRepository.pageView(AnalyticsEvent.noticeEditBody(
      context.read<NoticeBloc>().state.entity!.id));
  @override
  void didPopNext() =>
      AnalyticsRepository.pageView(AnalyticsEvent.noticeEditBody(
          context.read<NoticeBloc>().state.entity!.id));

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => sl<AiBloc>(),
      child: BlocListener<AiBloc, AiState>(
        listener: (context, state) => state.mapOrNull(
          error: (error) => context.showToast(error.message, statusCode: error.statusCode),
        ),
        child: _Layout(showEnglish: widget.showEnglish),
      ),
    );
  }
}

class _Layout extends StatefulWidget {
  const _Layout({this.showEnglish = false});

  final bool showEnglish;

  @override
  State<_Layout> createState() => _LayoutState();
}

class _LayoutState extends State<_Layout> with SingleTickerProviderStateMixin {
  late final _prevNotice = context.read<NoticeBloc>().state.entity!;
  late final _draft = context.read<NoticeWriteBloc>().state.draft;
  late final _koreanTitleController = TextEditingController(
      text:
          _draft.titles[Language.ko] ?? _prevNotice.titles[Language.ko] ?? '');
  late final _koreanBodyController = QuillController(
    document: documentFromHtml(_draft.bodies[Language.ko] ??
        _prevNotice.contents[Language.ko] ??
        '<br/>'),
    selection: const TextSelection.collapsed(offset: 0),
    readOnly: _prevNotice.isPublished,
  );
  final _koreanTitleFocusNode = FocusNode();
  final _koreanBodyFocusNode = FocusNode();
  late final _englishTitleController = TextEditingController(
      text:
          _draft.titles[Language.en] ?? _prevNotice.titles[Language.en] ?? '');
  late final _englishBodyController = QuillController(
    document: documentFromHtml(_draft.bodies[Language.en] ??
        _prevNotice.contents[Language.en] ??
        '<br/>'),
    selection: const TextSelection.collapsed(offset: 0),
    readOnly: _prevNotice.contents[Language.en] != null,
  );
  final _englishTitleFocusNode = FocusNode();
  final _englishBodyFocusNode = FocusNode();
  late final _tabController = TabController(
    length: 2,
    vsync: this,
    initialIndex: widget.showEnglish ? 1 : 0,
  );

  @override
  void initState() {
    super.initState();
    _koreanTitleController.addListener(() => setState(noop));
    _koreanBodyController.addListener(() => setState(noop));
    _koreanTitleFocusNode.addListener(() => setState(noop));
    _koreanBodyFocusNode.addListener(() => setState(noop));
    _englishTitleController.addListener(() => setState(noop));
    _englishBodyController.addListener(() => setState(noop));
    _englishTitleFocusNode.addListener(() => setState(noop));
    _englishBodyFocusNode.addListener(() => setState(noop));
    _tabController.addListener(() => setState(() {
          _koreanBodyFocusNode.unfocus();
          _koreanTitleFocusNode.unfocus();
          _englishBodyFocusNode.unfocus();
          _englishTitleFocusNode.unfocus();
        }));
  }

  @override
  void dispose() {
    _koreanTitleController.dispose();
    _koreanBodyController.dispose();
    _koreanTitleFocusNode.dispose();
    _koreanBodyFocusNode.dispose();
    _englishTitleController.dispose();
    _englishBodyController.dispose();
    _englishTitleFocusNode.dispose();
    _englishBodyFocusNode.dispose();
    _tabController.dispose();
    super.dispose();
  }

  void _next() {
    _save();
    context.maybePop();
  }

  void _save() {
    final bloc = context.read<NoticeWriteBloc>()
      ..add(NoticeWriteEvent.setTitle(_koreanTitleController.text))
      ..add(NoticeWriteEvent.setBody(_koreanBodyController.html));
    if (_englishTitleController.text.isNotEmpty) {
      bloc
        ..add(
          NoticeWriteEvent.setTitle(_englishTitleController.text, Language.en),
        )
        ..add(NoticeWriteEvent.setBody(
          _englishBodyController.html,
          Language.en,
        ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final actionDisabled = _koreanTitleController.text.trim().isEmpty ||
        _koreanBodyController.plainTextEditingValue.text.trim().isEmpty ||
        (_tabController.index == 1 &&
            (_englishTitleController.text.trim().isEmpty ||
                _englishBodyController.plainTextEditingValue.text
                    .trim()
                    .isEmpty));
    return Scaffold(
      appBar: ZiggleAppBar.compact(
        backLabel: context.t.common.cancel,
        from: PageSource.noticeEditBody,
        title: Text(
          _tabController.index == 0
              ? context.t.notice.edit.title
              : context.t.notice.write.title,
        ),
        actions: [
          ZiggleButton.text(
            disabled: actionDisabled,
            onPressed: actionDisabled ? null : _next,
            child: Text(
              context.t.common.done,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
      body: KeyboardActions(
        theme: KeyboardActionsThemeData(
          elevation: 0,
          barColor: Palette.white,
          integratedBar: true,
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
              child: EditDeadline(deadline: _prevNotice.publishedAt),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: Row(
                children: [
                  LanguageToggle(
                      onToggle: (v) {
                        AnalyticsRepository.click(
                          AnalyticsEvent.noticeEditBodyToggleLanguage(
                              v ? Language.en : Language.ko),
                        );
                        _tabController.animateTo(v ? 1 : 0);
                      },
                      value: _tabController.index != 0),
                ],
              ),
            ),
            _buildEditors(),
            const SizedBox(height: 50),
          ],
        ),
      ),
    );
  }

  /// Wraps an [Editor] so its title gets the default keyboard bar and its body
  /// gets the rich text toolbar instead of Prev/Next/Done.
  Widget _withKeyboardBar({
    required FocusNode titleFocusNode,
    required FocusNode bodyFocusNode,
    required QuillController bodyController,
    required Widget child,
  }) {
    return KeyboardField(
      focusNode: titleFocusNode,
      child: KeyboardField(
        focusNode: bodyFocusNode,
        showArrows: false,
        toolbarButtons: [
          // The bar puts custom buttons after a Spacer; a dominant flex keeps
          // the toolbar left-aligned like before.
          (node) => Expanded(
            flex: 10000,
            child: Row(
              children: [
                for (final button in _buildToolbarButtons(bodyController))
                  button(node),
              ],
            ),
          ),
        ],
        child: child,
      ),
    );
  }

  Expanded _buildEditors() {
    return Expanded(
      child: TabBarView(
        controller: _tabController,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          if (_prevNotice.isPublished)
            Editor(
              titleDisabled: true,
              titleFocusNode: _koreanTitleFocusNode,
              bodyFocusNode: _koreanBodyFocusNode,
              titleController: _koreanTitleController,
              bodyController: _koreanBodyController,
            )
          else
            _withKeyboardBar(
              titleFocusNode: _koreanTitleFocusNode,
              bodyFocusNode: _koreanBodyFocusNode,
              bodyController: _koreanBodyController,
              child: Editor(
                titleDisabled: true,
                titleFocusNode: _koreanTitleFocusNode,
                bodyFocusNode: _koreanBodyFocusNode,
                titleController: _koreanTitleController,
                bodyController: _koreanBodyController,
              ),
            ),
          _withKeyboardBar(
            titleFocusNode: _englishTitleFocusNode,
            bodyFocusNode: _englishBodyFocusNode,
            bodyController: _englishBodyController,
            child: Editor(
              titleDisabled: _prevNotice.contents[Language.en] != null,
              onTranslate: () {
                AnalyticsRepository.click(
                    const AnalyticsEvent.noticeEditBodyUseAiTranslation());
                if (_englishBodyController.plainTextEditingValue.text
                    .trim()
                    .isNotEmpty) {
                  return;
                }
                _translate();
              },
              translateEnabled: _englishBodyController.plainTextEditingValue.text
                  .trim()
                  .isEmpty,
              titleFocusNode: _englishTitleFocusNode,
              bodyFocusNode: _englishBodyFocusNode,
              titleController: _englishTitleController,
              bodyController: _englishBodyController,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _translate() async {
    final bloc = context.read<AiBloc>();
    final blocker = bloc.stream.firstWhere((s) => s.hasResult);
    bloc.add(AiEvent.request(
      body: _koreanBodyController.html,
      lang: Language.en,
    ));
    final result = await blocker;
    if (!mounted) return;
    result.mapOrNull(
      loaded: (result) {
        AnalyticsRepository.action(
            const AnalyticsEvent.noticeEditBodyUseAiTranslation());
        return _englishBodyController.html = result.body;
      },
      error: (error) => context.showToast(error.message, statusCode: error.statusCode),
    );
  }

  List<KeyboardBarButtonBuilder> _buildToolbarButtons(
    QuillController controller,
  ) {
    return [
      (_) => _buildToggleButton(
            controller: controller,
            attribute: Attribute.h1,
            child: Assets.icons.heading.svg(),
          ),
      (_) => _buildToggleButton(
            controller: controller,
            attribute: Attribute.h2,
            child: Assets.icons.subheading.svg(),
          ),
      (_) => _buildToggleButton(
            controller: controller,
            attribute: Attribute.bold,
            child: Assets.icons.bold.svg(),
          ),
      (_) => _buildToggleButton(
            controller: controller,
            attribute: Attribute.italic,
            child: Assets.icons.italic.svg(),
          ),
      (_) => QuillToolbarLinkStyleButton(
            controller: controller,
            options: QuillToolbarLinkStyleButtonOptions(
              childBuilder: (dynamic options, dynamic _) => _buildIcon(
                onPressed: () {
                  showCupertinoDialog<QuillTextLink>(
                    context: context,
                    barrierDismissible: true,
                    builder: (context) => LinkDialog(controller: controller),
                  ).then((link) => link?.submit(controller));
                  (options as QuillToolbarLinkStyleButtonOptions).afterButtonPressed
                      ?.call();
                },
                isToggled: QuillTextLink.isSelected(controller),
                child: Assets.icons.link.svg(),
              ),
            ),
          ),
      (_) => _buildToggleButton(
            controller: controller,
            attribute: Attribute.ul,
            child: Assets.icons.list.svg(),
          ),
      (_) => _buildToggleButton(
            controller: controller,
            attribute: Attribute.underline,
            child: Assets.icons.underline.svg(),
          ),
    ];
  }

  Widget _buildToggleButton({
    required Attribute<dynamic> attribute,
    required Widget child,
    required QuillController controller,
  }) =>
      QuillToolbarToggleStyleButton(
        attribute: attribute,
        controller: controller,
        options: QuillToolbarToggleStyleButtonOptions(
          // Typed parameters fail flutter_quill's runtime check against its
          // `(dynamic, dynamic)` childBuilder type, so cast inside instead.
          childBuilder: (dynamic _, dynamic extraOptions) {
            final extra = extraOptions as QuillToolbarToggleStyleButtonExtraOptions;
            return _buildIcon(
              onPressed: extra.onPressed,
              isToggled: extra.isToggled,
              child: child,
            );
          },
        ),
      );

  Widget _buildIcon({
    required VoidCallback? onPressed,
    required bool isToggled,
    required Widget child,
  }) =>
      GestureDetector(
        onTap: onPressed,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isToggled ? Palette.primary.withValues(alpha: 0.4) : null,
          ),
          child: child,
        ),
      );
}
