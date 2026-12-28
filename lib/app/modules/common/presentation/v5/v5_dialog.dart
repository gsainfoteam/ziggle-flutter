import 'package:flutter/material.dart';
import 'package:ziggle/gen/strings.g.dart';

import 'v5_button.dart';
import 'v5_style.dart';

Future<T?> showV5Dialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool barrierDismissible = false,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  barrierLabel: barrierDismissible
      ? MaterialLocalizations.of(context).modalBarrierDismissLabel
      : null,
  barrierColor: const Color(0x66000000),
  pageBuilder: (context, _, _) => builder(context),
);

class V5DialogFrame extends StatelessWidget {
  const V5DialogFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedPadding(
    padding: MediaQuery.viewInsetsOf(context),
    duration: const Duration(milliseconds: 100),
    curve: Curves.decelerate,
    child: Material(
      type: MaterialType.transparency,
      child: DefaultTextStyle(
        style: V5.label16,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(10),
            child: Container(
              width: 300,
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              decoration: BoxDecoration(
                color: const Color(0xffffffff),
                borderRadius: BorderRadius.circular(20),
              ),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}

class V5Dialog extends StatelessWidget {
  const V5Dialog({
    super.key,
    required this.title,
    this.description,
    required this.confirmLabel,
    this.cancelLabel,
    this.danger = false,
    this.alert = false,
    this.onConfirm,
  }) : _verticalActions = null;

  const V5Dialog.vertical({
    super.key,
    required this.title,
    this.description,
    required List<Widget> actions,
  }) : confirmLabel = '',
       cancelLabel = null,
       danger = false,
       alert = false,
       onConfirm = null,
       _verticalActions = actions;

  final String title;
  final String? description;
  final String confirmLabel;
  final String? cancelLabel;
  final bool danger;
  final bool alert;
  final void Function(BuildContext)? onConfirm;
  final List<Widget>? _verticalActions;

  Future<bool> show(BuildContext context) async =>
      await showV5Dialog<bool>(context, builder: (_) => this) ?? false;

  @override
  Widget build(BuildContext context) => V5DialogFrame(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: alert ? 16 : 20,
      children: [
        Column(
          spacing: 6,
          children: [
            Text(title, textAlign: TextAlign.center, style: V5.label16Semi),
            if (description case final text? when text.isNotEmpty)
              Text(
                text,
                textAlign: TextAlign.center,
                style: V5.caption13.copyWith(color: V5.gray600),
              ),
          ],
        ),
        if (_verticalActions case final actions?)
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: actions,
          )
        else
          Row(
            spacing: 8,
            children: [
              if (!alert)
                Expanded(
                  child: V5Button(
                    label: cancelLabel ?? context.t.common.cancel,
                    style: V5ButtonStyle.outline,
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
              Expanded(
                child: V5Button(
                  label: confirmLabel,
                  style: danger ? V5ButtonStyle.danger : V5ButtonStyle.primary,
                  onPressed: () => onConfirm != null
                      ? onConfirm!(context)
                      : Navigator.pop(context, true),
                ),
              ),
            ],
          ),
      ],
    ),
  );
}
