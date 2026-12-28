import 'package:flutter/cupertino.dart';
import 'package:ziggle/app/modules/common/presentation/v5/ui_mode.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_dialog.dart';
import 'package:ziggle/app/values/palette.dart';
import 'package:ziggle/gen/strings.g.dart';

extension BuildContextX on BuildContext {
  Future<T?> showDialog<T>({
    required String title,
    required String content,
    String? confirmLabel,
    bool danger = true,
    void Function(BuildContext)? onConfirm,
    List<Widget> Function(BuildContext)? buildActions,
  }) {
    if (UiMode.useV5 && buildActions == null) {
      return showV5Dialog<T>(
        this,
        builder: (context) => V5Dialog(
          title: title,
          description: content,
          confirmLabel: confirmLabel ?? context.t.common.confirm,
          danger: danger,
          onConfirm: onConfirm == null
              ? (dialogContext) => Navigator.of(dialogContext).pop()
              : (dialogContext) => onConfirm(dialogContext),
        ),
      );
    }
    return showCupertinoDialog<T>(
      context: this,
      builder: (context) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(content),
        actions: buildActions != null
            ? buildActions(context)
            : [
                CupertinoDialogAction(
                  onPressed: () => Navigator.of(context).pop(),
                  textStyle: const TextStyle(color: Palette.gray),
                  child: Text(context.t.common.cancel),
                ),
                CupertinoDialogAction(
                  isDestructiveAction: true,
                  onPressed: () => onConfirm == null
                      ? Navigator.of(context).pop()
                      : onConfirm.call(context),
                  child: Text(context.t.common.confirm),
                ),
              ],
      ),
    );
  }
}
