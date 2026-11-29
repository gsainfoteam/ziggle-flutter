import 'package:flutter/material.dart';

extension BuildContextX on BuildContext {
  void showToast(String message, {int? statusCode}) {
    if (statusCode == 401) return;
    ScaffoldMessenger.of(this)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
