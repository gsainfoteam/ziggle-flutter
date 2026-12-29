import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/gen/fonts.gen.dart';

/// Generates the two 315x315 preview thumbnail PNGs used in
/// `V5ExperienceSheet` into `assets/images/v5/`.
///
/// Run from the repository root:
///   flutter test tool/generate_v5_experience_images_test.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const logicalSize = 105.0;
  const pixelScale = 3.0;
  const outputPixels = 315;
  final outDir = Directory('assets/images/v5');

  setUpAll(() async {
    await _loadFonts();
    if (!outDir.existsSync()) {
      outDir.createSync(recursive: true);
    }
  });

  Future<void> renderPng(
    String filename,
    void Function(Canvas canvas) paint,
  ) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      const Rect.fromLTWH(0, 0, outputPixels * 1.0, outputPixels * 1.0),
    );
    canvas.scale(pixelScale);
    canvas.clipRect(const Rect.fromLTWH(0, 0, logicalSize, logicalSize));
    paint(canvas);
    final picture = recorder.endRecording();
    final image = await picture.toImage(outputPixels, outputPixels);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('${outDir.path}/$filename').writeAsBytes(
      bytes!.buffer.asUint8List(),
    );
    image.dispose();
    picture.dispose();
  }

  void drawText(
    Canvas canvas, {
    required String text,
    required TextStyle style,
    required Offset offset,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, offset);
    painter.dispose();
  }

  test('generate v5 experience preview thumbnails (315x315)', () async {
    await renderPng('preview_recruit.png', (canvas) {
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, logicalSize, logicalSize),
        Paint()..color = const Color(0xffffffff),
      );
      canvas.drawOval(
        const Rect.fromLTWH(43.75, 12.25, 80.5, 80.5),
        Paint()..color = const Color(0xfff59a9a),
      );
      canvas.drawOval(
        const Rect.fromLTWH(-10.5, 12.25, 80.5, 80.5),
        Paint()..color = const Color(0xffeb5f62).withValues(alpha: 0.95),
      );
      drawText(
        canvas,
        text: '2027 봄학기',
        style: const TextStyle(
          fontFamily: 'Pretendard',
          fontWeight: FontWeight.w500,
          fontSize: 7.0,
          color: Color(0xffffffff),
          height: 1.0,
        ),
        offset: const Offset(7.7, 33.25),
      );
      drawText(
        canvas,
        text: '신규 부원\n모집',
        style: const TextStyle(
          fontFamily: FontFamily.bithumbGothic,
          fontWeight: FontWeight.w700,
          fontSize: 13.3,
          height: 15.4 / 13.3,
          color: Color(0xffffffff),
        ),
        offset: const Offset(7.35, 43.05),
      );
    });

    await renderPng('preview_schedule.png', (canvas) {
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, logicalSize, logicalSize),
        Paint()..color = const Color(0xffffffff),
      );
      drawText(
        canvas,
        text: '지원 일정',
        style: const TextStyle(
          fontFamily: FontFamily.bithumbGothic,
          fontWeight: FontWeight.w700,
          fontSize: 9.8,
          height: 1.0,
          color: Color(0xffeb5f62),
        ),
        offset: const Offset(8.1, 9.5),
      );
      final linePaint = Paint()..color = const Color(0xfff9cfcf);
      for (final y in const [37.15, 58.5]) {
        canvas.drawRect(Rect.fromLTWH(10.55, y, 1.05, 15.05), linePaint);
      }
      final dotPaint = Paint()..color = const Color(0xffeb5f62);
      for (final y in const [31.55, 52.9, 74.25]) {
        canvas.drawOval(Rect.fromLTWH(8.8, y, 4.55, 4.55), dotPaint);
      }
      const items = [
        (29.1, 37.5, '서류 접수', '3월 5일까지'),
        (50.45, 58.85, '면접', '3월 8일 ~ 9일'),
        (71.8, 80.2, '결과 발표', '3월 12일'),
      ];
      for (final (titleY, descY, title, desc) in items) {
        drawText(
          canvas,
          text: title,
          style: const TextStyle(
            fontFamily: 'Pretendard',
            fontWeight: FontWeight.w700,
            fontSize: 6.65,
            height: 1.0,
            color: Color(0xff303030),
          ),
          offset: Offset(18.6, titleY),
        );
        drawText(
          canvas,
          text: desc,
          style: const TextStyle(
            fontFamily: 'Pretendard',
            fontWeight: FontWeight.w500,
            fontSize: 5.25,
            height: 1.0,
            color: Color(0xff717171),
          ),
          offset: Offset(18.6, descY),
        );
      }
    });

    for (final name in const ['preview_recruit.png', 'preview_schedule.png']) {
      final file = File('${outDir.path}/$name');
      expect(file.existsSync(), isTrue);
      expect(file.lengthSync(), greaterThan(0));
    }
  });
}

Future<void> _loadFonts() async {
  Future<void> loadFamily(String family, List<String> paths) async {
    final loader = FontLoader(family);
    var loaded = 0;
    for (final path in paths) {
      final file = File(path);
      if (file.existsSync()) {
        final bytes = await file.readAsBytes();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
        loaded++;
      }
    }
    if (loaded == 0) {
      throw StateError('Required font family "$family" could not be loaded.');
    }
    await loader.load();
  }

  final home = Platform.environment['HOME'] ?? '';
  await loadFamily('Pretendard', [
    '$home/Library/Fonts/Pretendard-Regular.otf',
    '$home/Library/Fonts/Pretendard-Medium.otf',
    '$home/Library/Fonts/Pretendard-SemiBold.otf',
    '$home/Library/Fonts/Pretendard-Bold.otf',
  ]);
  await loadFamily(FontFamily.bithumbGothic, [
    'assets/fonts/BithumbGothic/BithumbGothic-Basic.otf',
    'assets/fonts/BithumbGothic/BithumbGothic-Original.otf',
  ]);
}
