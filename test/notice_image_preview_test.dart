import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/notice_image_viewer.dart';

/// Resolves its key synchronously, like a network image already in memory.
class _Image extends ImageProvider<_Image> {
  const _Image();

  @override
  Future<_Image> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);
}

/// Hands out each load as a [Completer], so a test decides when each image's
/// first frame arrives.
class _ControlledImage extends ImageProvider<_ControlledImage> {
  final loads = <Completer<ImageInfo>>[];

  @override
  Future<_ControlledImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _ControlledImage key,
    ImageDecoderCallback decode,
  ) {
    final load = Completer<ImageInfo>();
    loads.add(load);
    return OneFrameImageStreamCompleter(load.future);
  }
}

/// The provider of each image that has painted a frame.
Iterable<ImageProvider> _paintedImages(WidgetTester tester) => find
    .byType(RawImage)
    .evaluate()
    .where((raw) => (raw.widget as RawImage).image != null)
    .map((raw) {
      late ImageProvider provider;
      raw.visitAncestorElements((ancestor) {
        final widget = ancestor.widget;
        if (widget is! Image) return true;
        provider = widget.image;
        return false;
      });
      return provider;
    });

void main() {
  testWidgets('decodes notice images at the screen width in pixels', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1179, 2556)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    const original = AssetImage('poster.png');
    late ImageProvider preview;
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          preview = noticeImagePreview(context, original);
          return const SizedBox();
        },
      ),
    );

    expect(preview, isA<ResizeImage>());
    final resized = preview as ResizeImage;
    expect(resized.imageProvider, original);
    expect(resized.width, 1179);
    expect(resized.height, isNull);
    expect(resized.allowUpscaling, isFalse);
  });

  testWidgets('the detail page and the viewer share one preview cache key', (
    tester,
  ) async {
    const original = _Image();
    final previews = <ImageProvider>[];
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          previews
            ..add(noticeImagePreview(context, original))
            ..add(noticeImagePreview(context, original));
          return const SizedBox();
        },
      ),
    );

    final keys = <Object>[];
    for (final preview in previews) {
      preview.obtainKey(ImageConfiguration.empty).then(keys.add);
    }
    expect(keys, hasLength(2));
    expect(keys.first, keys.last);
  });

  testWidgets(
    'the viewer shows the preview until the original has its first frame',
    (tester) async {
      final original = _ControlledImage();
      final previewFrame = (await tester.runAsync(
        () => createTestImage(width: 4, height: 4),
      ))!;
      final originalFrame = (await tester.runAsync(
        () => createTestImage(width: 8, height: 8),
      ))!;

      // The detail page has already decoded the preview.
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      );
      final precached = precacheImage(
        noticeImagePreview(context, original),
        context,
      );
      original.loads.single.complete(ImageInfo(image: previewFrame));
      await tester.runAsync(() => precached);

      await tester.pumpWidget(
        MaterialApp(home: NoticeImageViewer(images: [original])),
      );
      await tester.pump();

      expect(original.loads, hasLength(2));
      expect(_paintedImages(tester).single, isA<ResizeImage>());

      original.loads.last.complete(ImageInfo(image: originalFrame));
      await tester.pump();
      await tester.pump();

      expect(_paintedImages(tester).single, same(original));
    },
  );
}
