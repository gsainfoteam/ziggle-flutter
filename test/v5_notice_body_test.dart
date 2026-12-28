import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_skeleton.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/notice_body.dart';

class _ProbeWebView extends StatefulWidget {
  const _ProbeWebView({
    required this.onInit,
    required this.onDispose,
    required this.onResizeReady,
    required this.onResize,
  });

  final VoidCallback onInit;
  final VoidCallback onDispose;
  final void Function(void Function(double)) onResizeReady;
  final void Function(double) onResize;

  @override
  State<_ProbeWebView> createState() => _ProbeWebViewState();
}

class _ProbeWebViewState extends State<_ProbeWebView> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
    widget.onResizeReady(widget.onResize);
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const ColoredBox(color: Colors.amber);
}

void main() {
  testWidgets(
    'NoticeBody keeps WebView mounted when skeleton hides and accepts late height growth',
    (tester) async {
      var initCount = 0;
      var disposeCount = 0;
      late void Function(double) triggerResize;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  NoticeBody(
                    body: '<p>본문</p>',
                    placeholderBuilder: (animate) =>
                        V5DetailBodySkeleton(animate: animate),
                    webViewBuilder: (onResize, _) => _ProbeWebView(
                      onInit: () => initCount++,
                      onDispose: () => disposeCount++,
                      onResizeReady: (fn) => triggerResize = fn,
                      onResize: onResize,
                    ),
                  ),
                  const Text('FOOTER'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(initCount, 1);
      expect(disposeCount, 0);
      expect(find.byType(V5DetailBodySkeleton), findsOneWidget);

      // Zero-height noise must not hide the skeleton.
      triggerResize(0);
      await tester.pump();
      expect(find.byType(V5DetailBodySkeleton), findsOneWidget);

      // Initial layout before poster image loads.
      triggerResize(220);
      await tester.pumpAndSettle();
      expect(find.byType(V5DetailBodySkeleton), findsNothing);
      expect(initCount, 1);
      expect(disposeCount, 0);
      expect(tester.getSize(find.byType(_ProbeWebView)).height, 220);

      // Late image/webfont load grows height; WebView stays mounted and expands.
      triggerResize(1640);
      await tester.pumpAndSettle();
      expect(initCount, 1);
      expect(disposeCount, 0);
      expect(tester.getSize(find.byType(_ProbeWebView)).height, 1640);
      expect(find.text('FOOTER'), findsOneWidget);
    },
  );

  testWidgets(
    'a loaded empty document accepts the fetched body at zero height',
    (tester) async {
      final updates = <String>[];
      late ValueChanged<Future<void> Function(String)> ready;
      late ValueChanged<double> resize;

      Future<void> pumpBody(String body) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NoticeBody(
              body: body,
              placeholderBuilder: (animate) =>
                  V5DetailBodySkeleton(animate: animate),
              webViewBuilder: (onResize, onReady) {
                resize = onResize;
                ready = onReady;
                return const SizedBox();
              },
            ),
          ),
        ),
      );

      await pumpBody('');
      resize(0);
      await pumpBody('<p>Fetched notice</p>');
      expect(updates, isEmpty);
      expect(find.byType(V5DetailBodySkeleton), findsOneWidget);

      ready((html) async {
        updates.add(html);
        resize(72);
      });
      await tester.pumpAndSettle();
      expect(updates, ['<p>Fetched notice</p>']);
      expect(find.byType(V5DetailBodySkeleton), findsNothing);
    },
  );
}
