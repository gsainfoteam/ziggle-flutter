import 'package:flutter/material.dart';

extension BuildContextX on BuildContext {
  void showToast(String message) {
    if (ModalRoute.of(this)?.isCurrent == false) return;
    ScaffoldMessenger.of(this)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
  }
}
