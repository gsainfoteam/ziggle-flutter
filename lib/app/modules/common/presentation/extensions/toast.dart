import 'package:flutter/material.dart';
import 'package:ziggle/app/modules/common/presentation/v5/ui_mode.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_toast.dart';

export 'package:ziggle/app/modules/common/presentation/v5/v5_toast.dart'
    show ToastType;

extension BuildContextX on BuildContext {
  void showToast(
    String message, {
    int? statusCode,
    ToastType type = ToastType.error,
    Duration? duration,
  }) {
    if (statusCode == 401) return;
    if (UiMode.useV5) {
      if (V5Toast.show(
        this,
        message: message,
        type: type,
        duration: duration ?? V5Toast.displayDuration,
      )) {
        return;
      }
    }
    ScaffoldMessenger.maybeOf(this)
      ?..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: duration ?? const Duration(seconds: 4),
        ),
      );
  }
}
