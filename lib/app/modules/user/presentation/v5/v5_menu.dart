import 'package:flutter/material.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/gen/assets.gen.dart';

/// A card of [rows] with inset dividers between them.
class V5MenuCard extends StatelessWidget {
  const V5MenuCard({super.key, required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: V5.card,
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            for (final (index, row) in rows.indexed) ...[
              if (index > 0)
                const Divider(
                  height: 1,
                  thickness: 1,
                  indent: 16,
                  endIndent: 16,
                  color: V5.gray200,
                ),
              row,
            ],
          ],
        ),
      ),
    );
  }
}

class V5MenuRow extends StatelessWidget {
  const V5MenuRow({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.danger = false,
    this.onTap,
  });

  final SvgGenImage? icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool danger;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        highlightColor: V5.gray100,
        splashFactory: NoSplash.splashFactory,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            spacing: 12,
            children: [
              ?icon?.svg(width: 22, height: 22),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: danger
                          ? V5.label16.copyWith(color: V5.orange500)
                          : V5.label16,
                    ),
                    if (subtitle case final subtitle?)
                      Text(
                        subtitle,
                        style: V5.caption12.copyWith(color: V5.gray500),
                      ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

class V5Chevron extends StatelessWidget {
  const V5Chevron({super.key});

  @override
  Widget build(BuildContext context) =>
      Assets.icons.v5.chevron.svg(width: 18, height: 18);
}

class V5Toggle extends StatelessWidget {
  const V5Toggle({super.key, required this.value});

  final bool value;

  static const _duration = Duration(milliseconds: 150);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      child: AnimatedContainer(
        duration: _duration,
        width: 46,
        height: 28,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: value ? V5.gray900 : V5.gray200,
          borderRadius: BorderRadius.circular(14),
        ),
        child: AnimatedAlign(
          duration: _duration,
          curve: Curves.easeOut,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: const DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Color(0x26000000),
                  offset: Offset(0, 1),
                  blurRadius: 2,
                ),
              ],
            ),
            child: SizedBox.square(dimension: 24),
          ),
        ),
      ),
    );
  }
}
