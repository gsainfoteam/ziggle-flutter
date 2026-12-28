import 'dart:io';

import 'package:dotted_border/dotted_border.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_dialog.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_skeleton.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

class V5EditorData {
  V5EditorData({
    required String title,
    required Document body,
    required bool readOnly,
    required VoidCallback onChanged,
    required VoidCallback onFocus,
  }) : title = TextEditingController(text: title),
       body = QuillController(
         document: body,
         selection: const TextSelection.collapsed(offset: 0),
         readOnly: readOnly,
       ) {
    this.title.addListener(onChanged);
    this.body.addListener(onChanged);
    bodyFocus.addListener(onFocus);
  }
  final TextEditingController title;
  final QuillController body;
  final bodyFocus = FocusNode();
  final scroll = ScrollController();
  bool get empty => body.document.toPlainText().trim().isEmpty;
  bool get valid => title.text.trim().isNotEmpty && !empty;
  void dispose() {
    title.dispose();
    body.dispose();
    bodyFocus.dispose();
    scroll.dispose();
  }
}

class V5Editor extends StatelessWidget {
  const V5Editor({
    super.key,
    required this.data,
    required this.author,
    required this.english,
    required this.editing,
    required this.photos,
    required this.originalImages,
    required this.onPhotosChanged,
    @visibleForTesting this.pickPhotos,
  });
  final V5EditorData data;
  final String author;
  final bool english, editing;
  final List<File> photos;
  final List<ImageProvider>? originalImages;
  final VoidCallback onPhotosChanged;
  final Future<List<File>> Function()? pickPhotos;

  @override
  Widget build(BuildContext context) {
    final t = context.t.v5.compose;
    final count = originalImages?.length ?? photos.length;
    final titleReadOnly = editing && !english || data.body.readOnly;
    final icons = Assets.icons.v5;
    DefaultTextBlockStyle block(TextStyle style) => DefaultTextBlockStyle(
      style,
      HorizontalSpacing.zero,
      VerticalSpacing.zero,
      VerticalSpacing.zero,
      null,
    );
    return Container(
      decoration: V5.card,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Row(
            spacing: 6,
            children: [
              (english || editing ? icons.detailAuthor : icons.composeAuthor)
                  .svg(),
              Expanded(
                child: Text(
                  author,
                  style: V5.label14.copyWith(color: V5.gray600),
                ),
              ),
            ],
          ),
          Semantics(
            identifier: 'write.title',
            child: TextField(
              controller: data.title,
              readOnly: titleReadOnly,
              autofocus: !editing && !english && data.title.text.isEmpty,
              style: V5.title20,
              cursorColor: V5.orange500,
              maxLines: null,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => data.bodyFocus.requestFocus(),
              decoration: InputDecoration.collapsed(
                hintText: context.t.notice.write.titleHint,
                hintStyle: V5.title20.copyWith(color: V5.gray400),
              ),
            ),
          ),
          const Divider(height: 1, color: V5.gray200),
          Semantics(
            identifier: 'write.body',
            child: TextSelectionTheme(
              data: const TextSelectionThemeData(cursorColor: V5.orange500),
              child: QuillEditor.basic(
                controller: data.body,
                focusNode: data.bodyFocus,
                scrollController: data.scroll,
                config: QuillEditorConfig(
                  scrollable: false,
                  // Quill interpolates this value into a JSON delta.
                  placeholder: t.bodyHint.replaceAll('\n', r'\n'),
                  customStyles: DefaultStyles(
                    paragraph: block(V5.body15),
                    placeHolder: block(V5.body15.copyWith(color: V5.gray400)),
                  ),
                ),
              ),
            ),
          ),
          if (english && count > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: V5.gray50,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                spacing: 8,
                children: [
                  icons.photo.svg(),
                  Expanded(
                    child: Text(
                      t.photos(count: count),
                      style: V5.label14.copyWith(color: V5.gray600),
                    ),
                  ),
                  Text(
                    t.shared,
                    style: V5.caption12.copyWith(color: V5.gray400),
                  ),
                ],
              ),
            ),
          if (!english && (!editing || count > 0))
            _PhotoStrip(
              editing: editing,
              photos: photos,
              originalImages: originalImages,
              onPhotosChanged: onPhotosChanged,
              pickPhotos: pickPhotos,
            ),
        ],
      ),
    );
  }
}

class _PhotoStrip extends StatefulWidget {
  const _PhotoStrip({
    required this.editing,
    required this.photos,
    required this.originalImages,
    required this.onPhotosChanged,
    this.pickPhotos,
  });

  final bool editing;
  final List<File> photos;
  final List<ImageProvider>? originalImages;
  final VoidCallback onPhotosChanged;
  final Future<List<File>> Function()? pickPhotos;

  @override
  State<_PhotoStrip> createState() => _PhotoStripState();
}

class _PhotoStripState extends State<_PhotoStrip> {
  bool _picking = false;

  Future<void> _pick() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final files = widget.pickPhotos != null
          ? await widget.pickPhotos!()
          : (await ImagePicker().pickMultiImage())
                .map((f) => File(f.path))
                .toList();
      if (!mounted || files.isEmpty) return;
      widget.photos.addAll(files);
      widget.onPhotosChanged();
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final icons = Assets.icons.v5;
    final count = widget.originalImages?.length ?? widget.photos.length;
    final pendingSlots = _picking ? 1 : 0;
    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: count + pendingSlots + (widget.editing ? 0 : 1),
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          if (_picking && index == count) {
            return const V5SkeletonBox(width: 76, height: 76, radius: 10);
          }
          if (index == count + pendingSlots) {
            return GestureDetector(
              onTap: _picking ? null : _pick,
              child: Container(
                width: 76,
                decoration: BoxDecoration(
                  color: V5.gray50,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: DottedBorder(
                  options: const RoundedRectDottedBorderOptions(
                    color: V5.gray300,
                    radius: Radius.circular(10),
                    dashPattern: [4, 3],
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        icons.photoAdd.svg(),
                        Text(
                          context.t.notice.write.addPhoto,
                          style: V5.caption12.copyWith(color: V5.gray500),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }
          final image =
              widget.originalImages?[index] ?? FileImage(widget.photos[index]);
          return Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: V5SkeletonImage(
                  image: ResizeImage(
                    image,
                    width: (76 * MediaQuery.devicePixelRatioOf(context)).ceil(),
                  ),
                  width: 76,
                  height: 76,
                  radius: 10,
                  fit: BoxFit.cover,
                ),
              ),
              if (!widget.editing)
                Positioned(
                  right: 3,
                  top: 3,
                  child: GestureDetector(
                    onTap: () {
                      widget.photos.removeAt(index);
                      widget.onPhotosChanged();
                    },
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                      ),
                      child: icons.cancelAi.svg(
                        semanticsLabel: context.t.notice.write.link.remove,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class V5FormatBar extends StatelessWidget {
  const V5FormatBar({super.key, required this.controller});
  final QuillController controller;
  @override
  Widget build(BuildContext context) {
    final icons = Assets.icons.v5;
    final a11y = context.t.v5.a11y;
    Widget button(
      SvgGenImage icon,
      bool active,
      VoidCallback? tap, {
      required String label,
      bool isToggle = true,
    }) => Semantics(
      button: true,
      label: label,
      toggled: isToggle ? active : null,
      enabled: tap != null,
      onTap: tap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: tap,
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? V5.gray100 : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: icon.svg(),
        ),
      ),
    );
    Widget toggle(Attribute attr, SvgGenImage icon, String label) =>
        QuillToolbarToggleStyleButton(
          attribute: attr,
          controller: controller,
          options: QuillToolbarToggleStyleButtonOptions(
            childBuilder: (dynamic _, dynamic value) {
              final extra = value as QuillToolbarToggleStyleButtonExtraOptions;
              return button(
                icon,
                extra.isToggled,
                extra.onPressed,
                label: label,
              );
            },
          ),
        );
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: V5.gray200)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                spacing: 2,
                children: [
                  toggle(Attribute.h1, icons.h1, a11y.formatH1),
                  toggle(Attribute.h2, icons.h2, a11y.formatH2),
                  toggle(Attribute.bold, icons.bold, a11y.formatBold),
                  toggle(Attribute.italic, icons.italic, a11y.formatItalic),
                  button(
                    icons.formatLink,
                    QuillTextLink.isSelected(controller),
                    () async {
                      final link = await showV5Dialog<QuillTextLink>(
                        context,
                        barrierDismissible: true,
                        builder: (_) => _V5LinkDialog(controller: controller),
                      );
                      link?.submit(controller);
                    },
                    label: a11y.formatLink,
                  ),
                  toggle(Attribute.ul, icons.bullet, a11y.formatBullet),
                  toggle(
                    Attribute.underline,
                    icons.underline,
                    a11y.formatUnderline,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(
            height: 24,
            child: VerticalDivider(width: 1, color: V5.gray200),
          ),
          button(
            icons.keyboardDown,
            false,
            () => FocusScope.of(context).unfocus(),
            label: a11y.hideKeyboard,
            isToggle: false,
          ),
        ],
      ),
    );
  }
}

final _v5LinkRegExp = RegExp(
  r'^https?:\/\/[\w\-]+(\.[\w\-]+)*(:\d+)?([\/\?#].*)?$',
  caseSensitive: false,
);

class _V5LinkDialog extends StatefulWidget {
  const _V5LinkDialog({required this.controller});
  final QuillController controller;

  @override
  State<_V5LinkDialog> createState() => _V5LinkDialogState();
}

class _V5LinkDialogState extends State<_V5LinkDialog> {
  late final _initial = QuillTextLink.prepare(widget.controller);
  late final _text = TextEditingController(text: _initial.text);
  late final _link = TextEditingController(text: _initial.link ?? '');

  @override
  void dispose() {
    _text.dispose();
    _link.dispose();
    super.dispose();
  }

  Widget _field(
    TextEditingController controller,
    String hint, {
    TextInputType? keyboardType,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: V5.gray100,
      borderRadius: BorderRadius.circular(12),
    ),
    child: TextField(
      controller: controller,
      keyboardType: keyboardType,
      onChanged: (_) => setState(() {}),
      style: V5.body15,
      cursorColor: V5.orange500,
      decoration: InputDecoration.collapsed(
        hintText: hint,
        hintStyle: V5.body15.copyWith(color: V5.gray400),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final labels = context.t.notice.write.link;
    final hasLink = _initial.link != null;
    final valid =
        _text.text.isNotEmpty &&
        _link.text.isNotEmpty &&
        _v5LinkRegExp.hasMatch(_link.text);
    return V5DialogFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 20,
        children: [
          Text(
            labels.link,
            textAlign: TextAlign.center,
            style: V5.label16Semi,
          ),
          Column(
            spacing: 8,
            children: [
              _field(_text, labels.text),
              _field(_link, labels.link, keyboardType: TextInputType.url),
            ],
          ),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: hasLink
                    ? V5Button(
                        label: labels.remove,
                        style: V5ButtonStyle.danger,
                        onPressed: () => Navigator.pop(
                          context,
                          QuillTextLink(_text.text, null),
                        ),
                      )
                    : V5Button(
                        label: context.t.common.cancel,
                        style: V5ButtonStyle.outline,
                        onPressed: () => Navigator.pop(context),
                      ),
              ),
              Expanded(
                child: V5Button(
                  label: hasLink ? labels.change : labels.add,
                  onPressed: valid
                      ? () => Navigator.pop(
                          context,
                          QuillTextLink(_text.text, _link.text),
                        )
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
