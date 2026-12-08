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
}
