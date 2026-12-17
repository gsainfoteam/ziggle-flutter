import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_flame_icon.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_lottie.dart';
import 'package:ziggle/gen/assets.gen.dart';

class _FlameHarness extends StatefulWidget {
  const _FlameHarness({super.key, required this.initialActive, this.size = 42});

  final bool initialActive;
  final double size;

  @override
  State<_FlameHarness> createState() => _FlameHarnessState();
}

class _FlameHarnessState extends State<_FlameHarness> {
  late bool active = widget.initialActive;

  void setActive(bool value) => setState(() => active = value);

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: V5FlameIcon(active: active, size: widget.size),
    ),
  );
}

void main() {
  test('decodeDotLottie parses flame.lottie dotLottie v2 archive', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final data = await rootBundle.load(Assets.lotties.flame);
    final composition = await decodeDotLottie(data.buffer.asUint8List());
    expect(composition, isNotNull);
    expect(composition!.duration.inMilliseconds, inInclusiveRange(650, 750));
  });

  testWidgets('initial active=true stays static without playing Lottie', (
    tester,
  ) async {
    await tester.pumpWidget(
      const _FlameHarness(initialActive: true, size: 32),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Lottie), findsNothing);
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(tester.getSize(find.byType(V5FlameIcon)), const Size(32, 32));
  });

  testWidgets(
    'false->true plays flame.lottie once and settles on static SVG; off cancels immediately; rapid tap restarts',
    (tester) async {
      final key = GlobalKey<_FlameHarnessState>();
      await tester.pumpWidget(_FlameHarness(key: key, initialActive: false));
      // Allow flame.lottie preload to finish.
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(find.byType(Lottie), findsNothing);
      expect(find.byType(SvgPicture), findsOneWidget);

      // false -> true starts Lottie playback inside exact 42x42 outer box.
      key.currentState!.setActive(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(Lottie), findsOneWidget);
      expect(tester.getSize(find.byType(V5FlameIcon)), const Size(42, 42));

      // Cancelling mid-animation returns immediately to static off SVG.
      key.currentState!.setActive(false);
      await tester.pump();
      expect(find.byType(Lottie), findsNothing);
      expect(find.byType(SvgPicture), findsOneWidget);

      // Tapping on again restarts Lottie from frame 0 and completes to static on SVG.
      key.currentState!.setActive(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final lottie = tester.widget<Lottie>(find.byType(Lottie));
      expect(lottie.controller!.value, lessThan(0.5));

      await tester.pumpAndSettle();
      expect(find.byType(Lottie), findsNothing);
      expect(find.byType(SvgPicture), findsOneWidget);
    },
  );
}
