import 'package:collection/collection.dart';
import 'package:flutter/widgets.dart';
import 'package:lottie/lottie.dart';
import 'package:ziggle/gen/assets.gen.dart';

/// Decodes dotLottie v2 (`a/*.json`) and v1 (`animations/*.json`) archives
/// using the bundled `lottie` package without adding another dependency.
Future<LottieComposition?> decodeDotLottie(List<int> bytes) =>
    LottieComposition.decodeZip(
      bytes,
      filePicker: (files) => files.firstWhereOrNull(
        (file) =>
            (file.name.startsWith('a/') ||
                file.name.startsWith('animations/')) &&
            file.name.endsWith('.json'),
      ),
    );

class V5LoadingIndicator extends StatelessWidget {
  const V5LoadingIndicator({super.key, this.size = 40, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    Widget child = Lottie.asset(
      Assets.lotties.match,
      decoder: decodeDotLottie,
      repeat: true,
      fit: BoxFit.contain,
    );
    if (color case final tint?) {
      child = ColorFiltered(
        colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
        child: child,
      );
    }
    return SizedBox.square(dimension: size, child: child);
  }
}
