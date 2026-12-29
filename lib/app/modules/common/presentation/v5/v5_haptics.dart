import 'package:flutter/services.dart';

/// Shared haptic feedback helper for v5 user-initiated actions.
abstract final class V5Haptics {
  static const _channel = MethodChannel('ziggle/haptics');
  static int _flameToken = 0;

  /// Warms up the native Core Haptics engine ahead of a flame ignition tap so
  /// the pattern starts without latency on `onTap`.
  static Future<void> prepareFlame() async {
    try {
      await _channel.invokeMethod<void>('prepareFlame');
    } on MissingPluginException {
      // No native haptic engine on this platform/test.
    } on PlatformException {
      // Ignore warm-up errors; `fire(true)` handles fallback.
    }
  }

  static Future<void> fire(bool active) async {
    final token = ++_flameToken;
    if (active) {
      try {
        final handled = await _channel.invokeMethod<bool>('playFlame');
        if (handled == true) return;
      } on MissingPluginException {
        // Fall back to standard mediumImpact when plugin is unavailable.
      } on PlatformException {
        // Fall back to standard mediumImpact on native playback error.
      }
      if (token == _flameToken) {
        await HapticFeedback.mediumImpact();
      }
      return;
    }

    try {
      await _channel.invokeMethod<void>('stopFlame');
    } on MissingPluginException {
      // Ignore when plugin is unavailable.
    } on PlatformException {
      // Ignore native stop error and still emit lightImpact.
    }
    if (token == _flameToken) {
      await HapticFeedback.lightImpact();
    }
  }

  static Future<void> reaction() => HapticFeedback.lightImpact();

  static Future<void> bookmark() => HapticFeedback.lightImpact();

  static Future<void> success() => HapticFeedback.mediumImpact();

  static Future<void> error() => HapticFeedback.heavyImpact();

  static Future<void> selection() => HapticFeedback.selectionClick();

  static Future<void> refresh() => HapticFeedback.lightImpact();
}
