import 'dart:math';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_haptics.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

String v5Date(BuildContext context, DateTime date) => DateFormat(
  'yyyy.MM.dd (E) HH:mm',
  Localizations.localeOf(context).toString(),
).format(date.toLocal());

class V5WriteNav extends StatelessWidget {
  const V5WriteNav({
    super.key,
    required this.title,
    this.backLabel,
    this.action,
    this.onAction,
    this.trailing,
    this.height = 50,
  });
  final String title;
  final String? backLabel;
  final String? action;
  final VoidCallback? onAction;
  final Widget? trailing;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Padding(
      padding: const EdgeInsets.only(left: 12, right: 16),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                button: true,
                identifier: 'back',
                label: backLabel == null ? context.t.v5.compose.close : null,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => context.maybePop(),
                  child: SizedBox(
                    height: height,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (backLabel == null)
                          Padding(
                            padding: const EdgeInsets.only(right: 20),
                            child: Assets.icons.v5.close.svg(),
                          )
                        else ...[
                          Assets.icons.v5.back.svg(),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(backLabel!, style: V5.label14),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(title, style: V5.nav17),
              ),
            ),
          ),
          SizedBox(
            width: 100,
            child: Align(
              alignment: Alignment.centerRight,
              child:
                  trailing ??
                  (action == null
                      ? null
                      : V5Button(
                          label: action!,
                          size: V5ButtonSize.small,
                          onPressed: onAction,
                        )),
            ),
          ),
        ],
      ),
    ),
  );
}

class V5WriteBar extends StatelessWidget {
  const V5WriteBar({
    super.key,
    required this.label,
    required this.onPublish,
    required this.onPreview,
    this.loading = false,
  });
  final String label;
  final VoidCallback? onPublish;
  final VoidCallback? onPreview;
  final bool loading;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(top: BorderSide(color: V5.gray200)),
    ),
    padding: EdgeInsets.fromLTRB(
      16,
      12,
      16,
      max(34, MediaQuery.paddingOf(context).bottom),
    ),
    child: Row(
      spacing: 8,
      children: [
        V5Button(
          label: context.t.notice.write.preview,
          icon: Assets.icons.v5.eye,
          style: V5ButtonStyle.outline,
          onPressed: onPreview,
        ),
        Expanded(
          child: V5Button(
            label: label,
            loading: loading,
            onPressed: onPublish,
          ),
        ),
      ],
    ),
  );
}

Future<T?> showV5Sheet<T>(
  BuildContext context, {
  required Widget child,
  Color background = Colors.white,
  double gap = 16,
}) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: background,
  barrierColor: const Color(0x66000000),
  showDragHandle: false,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      20,
      10,
      20,
      max(34, MediaQuery.paddingOf(context).bottom),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap,
      children: [
        Center(
          child: Container(
            width: 36,
            height: 5,
            decoration: BoxDecoration(
              color: V5.gray300,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
        child,
      ],
    ),
  ),
);

class V5SheetHeader extends StatelessWidget {
  const V5SheetHeader({super.key, required this.title, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text(title, style: V5.label16Semi),
            if (subtitle != null)
              Text(subtitle!, style: V5.caption12.copyWith(color: V5.gray500)),
          ],
        ),
      ),
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.pop(context),
        child: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Assets.icons.v5.sheetClose.svg(
            semanticsLabel: context.t.v5.compose.close,
          ),
        ),
      ),
    ],
  );
}

class V5SheetActions extends StatelessWidget {
  const V5SheetActions({
    super.key,
    required this.label,
    required this.onConfirm,
  });
  final String label;
  final VoidCallback? onConfirm;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 8,
    children: [
      V5Button(
        label: context.t.common.cancel,
        style: V5ButtonStyle.outline,
        onPressed: () => Navigator.pop(context),
      ),
      Expanded(
        child: V5Button(label: label, onPressed: onConfirm),
      ),
    ],
  );
}

class V5Badge extends StatelessWidget {
  const V5Badge({super.key, this.label = 'AI'});
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: label == 'AI' ? 4 : 5,
      vertical: 1,
    ),
    decoration: BoxDecoration(
      color: V5.orange50,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(label, style: V5.badge11.copyWith(color: V5.orange500)),
  );
}

class V5LanguageSegment extends StatelessWidget {
  const V5LanguageSegment({
    super.key,
    required this.english,
    required this.onChanged,
    this.showPlus = false,
    this.ai = false,
  });
  final bool english, showPlus, ai;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: V5.gray100,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: [
          for (final en in [false, true])
            Semantics(
              button: true,
              selected: en == english,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (en != english) V5Haptics.selection();
                  onChanged(en);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: en == english
                      ? BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(100),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x14000000),
                              blurRadius: 3,
                              offset: Offset(0, 1),
                            ),
                          ],
                        )
                      : null,
                  child: Row(
                    spacing: 4,
                    children: [
                      if (en && showPlus && !english)
                        Assets.icons.v5.tagAdd.svg(
                          width: 14,
                          height: 14,
                          colorFilter: const ColorFilter.mode(
                            V5.gray500,
                            BlendMode.srcIn,
                          ),
                        ),
                      Text(
                        en ? 'English' : '한국어',
                        style: V5.label14Bold.copyWith(
                          color: en == english ? V5.gray900 : V5.gray500,
                        ),
                      ),
                      if (en && ai) const V5Badge(),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
