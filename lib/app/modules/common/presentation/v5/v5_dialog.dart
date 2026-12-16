import 'package:flutter/widgets.dart';
import 'package:ziggle/gen/strings.g.dart';

import 'v5_button.dart';
import 'v5_style.dart';

class V5Dialog extends StatelessWidget {
  const V5Dialog({
    super.key,
    required this.title,
    required this.description,
    required this.confirmLabel,
    this.danger = false,
    this.alert = false,
  });

  final String title;
  final String description;
  final String confirmLabel;
  final bool danger;
  final bool alert;

  Future<bool> show(BuildContext context) async =>
      await showGeneralDialog<bool>(
        context: context,
        barrierColor: const Color(0x66000000),
        pageBuilder: (_, _, _) => this,
      ) ??
      false;

  @override
  Widget build(BuildContext context) => DefaultTextStyle(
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: alert ? 16 : 20,
            children: [
              Column(
                spacing: 6,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: V5.label16Semi,
                  ),
                  Text(
                    description,
                    textAlign: TextAlign.center,
                    style: V5.caption13.copyWith(color: V5.gray600),
                  ),
                ],
              ),
              Row(
                spacing: 8,
                children: [
                  if (!alert)
                    Expanded(
                      child: V5Button(
                        label: context.t.common.cancel,
                        style: V5ButtonStyle.outline,
                        onPressed: () => Navigator.pop(context, false),
                      ),
                    ),
                  Expanded(
                    child: V5Button(
                      label: confirmLabel,
                      style: danger
                          ? V5ButtonStyle.danger
                          : V5ButtonStyle.primary,
                      onPressed: () => Navigator.pop(context, true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
