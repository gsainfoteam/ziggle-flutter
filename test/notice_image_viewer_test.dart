import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_document_entity.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/notice_image_viewer.dart';

/// A 1×1 transparent PNG.
final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

List<ImageProvider> _images(int count) =>
    List.generate(count, (i) => MemoryImage(Uint8List.fromList([..._png, i])));

Future<void> _open(
  WidgetTester tester,
  List<ImageProvider> images, {
  int initialIndex = 0,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => NoticeImageViewer.show(
              context,
              images: images,
              initialIndex: initialIndex,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _doubleTap(WidgetTester tester) async {
  final center = tester.getCenter(find.byType(InteractiveViewer).first);
  await tester.tapAt(center);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tapAt(center);
  await tester.pumpAndSettle();
}

double _scale(WidgetTester tester) => tester
    .widget<InteractiveViewer>(find.byType(InteractiveViewer).first)
    .transformationController!
    .value
    .getMaxScaleOnAxis();

void main() {
  testWidgets('opens at the tapped image and swipes between images', (
    tester,
  ) async {
    await _open(tester, _images(3), initialIndex: 1);
    expect(find.text('2 / 3'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget);
  });

  testWidgets('a single image shows no page count', (tester) async {
    await _open(tester, _images(1));
    expect(find.textContaining(' / '), findsNothing);
  });

  testWidgets('double tap zooms in, locks paging, and zooms back out', (
    tester,
  ) async {
    await _open(tester, _images(2));

    await _doubleTap(tester);
    expect(_scale(tester), closeTo(2.5, 0.01));
    expect(
      tester.widget<PageView>(find.byType(PageView)).physics,
      isA<NeverScrollableScrollPhysics>(),
    );

    await _doubleTap(tester);
    expect(_scale(tester), closeTo(1, 0.01));
    expect(
      tester.widget<PageView>(find.byType(PageView)).physics,
      isA<PageScrollPhysics>(),
    );
  });

  testWidgets('dragging down closes the viewer', (tester) async {
    await _open(tester, _images(1));
    await tester.drag(find.byType(PageView), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(find.byType(NoticeImageViewer), findsNothing);
  });

  testWidgets('a short drag springs back', (tester) async {
    await _open(tester, _images(1));
    await tester.timedDrag(
      find.byType(PageView),
      const Offset(0, 40),
      const Duration(milliseconds: 500),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NoticeImageViewer), findsOneWidget);
  });

  testWidgets('the close button closes the viewer', (tester) async {
    await _open(tester, _images(1));
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(NoticeImageViewer), findsNothing);
  });

  test('image attachments are recognised by their extension', () {
    bool isImage(String name) =>
        NoticeDocumentEntity(name: name, url: '').isImage;

    expect(isImage('세미나 포스터.png'), isTrue);
    expect(isImage('(포스터)LISAthon ADAPT 2026(Final).PNG'), isTrue);
    expect(isImage('photo.jpeg'), isTrue);
    expect(isImage('붙임1. 공고문.pdf'), isFalse);
    expect(isImage('안내문.hwp'), isFalse);
    expect(isImage('png'), isFalse);
  });
}
