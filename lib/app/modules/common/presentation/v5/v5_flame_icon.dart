import 'package:flutter/widgets.dart';
import 'package:ziggle/gen/assets.gen.dart';

/// Logo-style flame vector framed inside a square [size]×[size] box
/// with Figma's 7% vertical / 16.28% horizontal inset.
class V5FlameIcon extends StatelessWidget {
  const V5FlameIcon({super.key, required this.active, required this.size});

  final bool active;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Padding(
      padding: EdgeInsets.symmetric(
        horizontal: size * 0.1628,
        vertical: size * 0.07,
      ),
      child: (active ? Assets.icons.v5.flameOn : Assets.icons.v5.flameOff).svg(
        fit: BoxFit.contain,
      ),
    ),
  );
}
