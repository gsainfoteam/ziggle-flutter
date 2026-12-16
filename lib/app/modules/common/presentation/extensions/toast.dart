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
  }) {
    if (statusCode == 401) return;
    if (UiMode.useV5) {
      V5Toast.show(this, message: message, type: type);
      return;
    }
    ScaffoldMessenger.of(this)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
