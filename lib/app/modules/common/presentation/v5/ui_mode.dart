import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/widgets.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_splash_page.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/event_type.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';
import 'package:ziggle/app/modules/user/data/repositories/v5_survey_repository.dart';
import 'package:ziggle/app/router.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/strings.g.dart';

enum UiModeChangeSource {
  profile('profile'),
  prompt('prompt');

  const UiModeChangeSource(this.code);
  final String code;
}

abstract final class UiMode {
  static bool get useV5 => sl.maybeGet<HiveSettingRepository>()?.useV5 ?? false;

  static Future<void> change(
    BuildContext context,
    bool enabled, {
    UiModeChangeSource source = UiModeChangeSource.profile,
  }) async {
    if (enabled == useV5) return;
    final root = context.router.root;
    try {
      await sl<HiveSettingRepository>().setUseV5(enabled);
    } catch (_) {
      if (context.mounted) context.showToast(context.t.v5.saveFailed);
      return;
    }
    sl.maybeGet<AnalyticsRepository>()?.logEvent(
      EventType.action,
      AnalyticsEvent.uiModeChanged(
        to: enabled ? 'v5' : 'legacy',
        source: source.code,
      ),
    );
    final survey = sl.maybeGet<V5SurveyRepository>();
    if (enabled) {
      if (survey != null) {
        unawaited(survey.recordV5Session(useV5: true));
      }
    } else if (source == UiModeChangeSource.profile) {
      survey?.scheduleRevertPromptIfNeeded();
    }
    if (enabled && root is AppRouter) {
      await V5SplashPage.preload();
      root.replayV5Splash();
      return;
    }
    root.replaceAll([
      const FeedRoute(),
    ], updateExistingRoutes: false);
  }
}
