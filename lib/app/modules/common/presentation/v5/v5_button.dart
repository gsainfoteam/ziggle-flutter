import 'package:flutter/widgets.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_pressable.dart';

import 'v5_style.dart';

enum V5ButtonSize {
  large(52),
  small(34);

  const V5ButtonSize(this.height);
  final double height;
}

enum V5ButtonStyle { primary, outline, danger }

class V5Button extends StatelessWidget {
  const V5Button({
    super.key,
    required this.label,
    required this.onPressed,
    this.style = V5ButtonStyle.primary,
    this.size = V5ButtonSize.large,
  });

  final String label;
  final VoidCallback? onPressed;
  final V5ButtonStyle style;
  final V5ButtonSize size;

  @override
  Widget build(BuildContext context) {
    const white = Color(0xffffffff);
    final outline = style == V5ButtonStyle.outline;
    return SizedBox(
      height: size.height,
      child: Semantics(
        button: true,
        enabled: onPressed != null,
        child: ZigglePressable(
          onPressed: onPressed,
          behavior: HitTestBehavior.opaque,
          decoration: BoxDecoration(
            color: switch (style) {
              V5ButtonStyle.primary => V5.gray900,
              V5ButtonStyle.outline => white,
              V5ButtonStyle.danger => V5.orange500,
            },
            border: outline ? Border.all(color: V5.gray200) : null,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Center(
            widthFactor: 1,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: V5.button15.copyWith(
                  color: outline ? V5.gray900 : white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
