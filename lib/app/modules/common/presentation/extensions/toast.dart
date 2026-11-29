import 'package:flutter/material.dart';

extension BuildContextX on BuildContext {
  void showToast(String message) {
    if (message.contains('status code of 401')) return;
    ScaffoldMessenger.of(this)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
  }
}
