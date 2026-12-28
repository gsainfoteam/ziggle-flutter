import 'package:flutter/services.dart';

/// Shared haptic feedback helper for v5 user-initiated actions.
abstract final class V5Haptics {
  static Future<void> fire(bool active) => active
      ? HapticFeedback.mediumImpact()
      : HapticFeedback.lightImpact();

  static Future<void> reaction() => HapticFeedback.lightImpact();

  static Future<void> bookmark() => HapticFeedback.lightImpact();

  static Future<void> success() => HapticFeedback.mediumImpact();

  static Future<void> error() => HapticFeedback.heavyImpact();

  static Future<void> selection() => HapticFeedback.selectionClick();

  static Future<void> refresh() => HapticFeedback.lightImpact();
}
