import 'package:flutter/widgets.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_pressable.dart';
import 'package:ziggle/gen/assets.gen.dart';

import 'v5_lottie.dart';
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
    this.icon,
    this.style = V5ButtonStyle.primary,
    this.size = V5ButtonSize.large,
    this.loading = false,
  });

  final String label;
  final SvgGenImage? icon;
  final VoidCallback? onPressed;
  final V5ButtonStyle style;
  final V5ButtonSize size;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    const white = Color(0xffffffff);
    final action = loading ? null : onPressed;
    final small = size == V5ButtonSize.small;
    final disabled = onPressed == null && !loading;
    final outline = style == V5ButtonStyle.outline;
    final fg = disabled
        ? V5.gray400
        : outline
        ? V5.gray900
        : white;
    return SizedBox(
      height: size.height,
      child: Semantics(
        button: true,
        enabled: action != null,
        label: label,
        onTap: action,
        excludeSemantics: true,
        child: ZigglePressable(
          onPressed: action,
          behavior: HitTestBehavior.opaque,
          haptic: false,
          decoration: BoxDecoration(
            color: disabled
                ? V5.gray200
                : switch (style) {
                    V5ButtonStyle.primary => V5.gray900,
                    V5ButtonStyle.outline => white,
                    V5ButtonStyle.danger => V5.orange500,
                  },
            border: outline ? Border.all(color: V5.gray200) : null,
            borderRadius: BorderRadius.circular(small ? 100 : 14),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: small
                  ? 14
                  : outline
                  ? 19
                  : 20,
            ),
            child: Center(
              widthFactor: 1,
              child: loading
                  ? V5LoadingIndicator(size: small ? 20 : 24, color: fg)
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: [
                          ?icon?.svg(width: 18, height: 18),
                          Text(
                            label,
                            style: (small ? V5.label14Bold : V5.button15)
                                .copyWith(color: fg),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
