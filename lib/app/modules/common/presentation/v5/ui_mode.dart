import 'package:auto_route/auto_route.dart';
import 'package:flutter/widgets.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/strings.g.dart';

abstract final class UiMode {
  static bool get useV5 => sl.maybeGet<HiveSettingRepository>()?.useV5 ?? false;

  static Future<void> change(BuildContext context, bool enabled) async {
    if (enabled == useV5) return;
    try {
      await sl<HiveSettingRepository>().setUseV5(enabled);
    } catch (_) {
      if (context.mounted) context.showToast(context.t.v5.saveFailed);
      return;
    }
    if (!context.mounted) return;
    context.router.root.replaceAll([
      const FeedRoute(),
    ], updateExistingRoutes: false);
  }
}
