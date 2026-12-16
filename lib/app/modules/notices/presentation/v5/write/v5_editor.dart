import 'dart:io';

import 'package:dotted_border/dotted_border.dart';
import 'package:flutter/cupertino.dart' show showCupertinoDialog;
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/link_dialog.dart';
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
  });
  final V5EditorData data;
  final String author;
  final bool english, editing;
  final List<File> photos;
  final List<ImageProvider>? originalImages;
  final VoidCallback onPhotosChanged;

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
            SizedBox(
              height: 76,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: count + (editing ? 0 : 1),
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  if (index == count) {
                    return GestureDetector(
                      onTap: () async {
                        final result = await ImagePicker().pickMultiImage();
                        if (!context.mounted || result.isEmpty) return;
                        photos.addAll(result.map((f) => File(f.path)));
                        onPhotosChanged();
                      },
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
                                  style: V5.caption12.copyWith(
                                    color: V5.gray500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }
                  final image =
                      originalImages?[index] ?? FileImage(photos[index]);
                  return Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image(
                          image: ResizeImage(
                            image,
                            width: (76 * MediaQuery.devicePixelRatioOf(context))
                                .ceil(),
                          ),
                          width: 76,
                          height: 76,
                          fit: BoxFit.cover,
                        ),
                      ),
                      if (!editing)
                        Positioned(
                          right: 3,
                          top: 3,
                          child: GestureDetector(
                            onTap: () {
                              photos.removeAt(index);
                              onPhotosChanged();
                            },
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white,
                              ),
                              child: icons.cancelAi.svg(
                                semanticsLabel:
                                    context.t.notice.write.link.remove,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
        ],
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
    Widget button(SvgGenImage icon, bool active, VoidCallback? tap) =>
        GestureDetector(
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
        );
    Widget toggle(Attribute attr, SvgGenImage icon) =>
        QuillToolbarToggleStyleButton(
          attribute: attr,
          controller: controller,
          options: QuillToolbarToggleStyleButtonOptions(
            childBuilder: (dynamic _, dynamic value) {
              final extra = value as QuillToolbarToggleStyleButtonExtraOptions;
              return button(icon, extra.isToggled, extra.onPressed);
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
                  toggle(Attribute.h1, icons.h1),
                  toggle(Attribute.h2, icons.h2),
                  toggle(Attribute.bold, icons.bold),
                  toggle(Attribute.italic, icons.italic),
                  button(
                    icons.formatLink,
                    QuillTextLink.isSelected(controller),
                    () async {
                      final link = await showCupertinoDialog<QuillTextLink>(
                        context: context,
                        barrierDismissible: true,
                        builder: (_) => LinkDialog(controller: controller),
                      );
                      if (context.mounted) link?.submit(controller);
                    },
                  ),
                  toggle(Attribute.ul, icons.bullet),
                  toggle(Attribute.underline, icons.underline),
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
          ),
        ],
      ),
    );
  }
}
