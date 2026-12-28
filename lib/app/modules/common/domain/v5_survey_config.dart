import 'dart:math' as math;

import 'package:flutter/widgets.dart';

enum V5SurveyType {
  home('v5_home'),
  write('v5_write'),
  revert('v5_revert');

  const V5SurveyType(this.code);
  final String code;
}

enum V5SurveyEntry {
  banner('banner'),
  profile('profile'),
  revert('revert');

  const V5SurveyEntry(this.code);
  final String code;
}

enum V5SurveyQuestion {
  feed('feed'),
  category('category'),
  detailFooter('detail_footer'),
  compose('compose'),
  options('options'),
  confirm('confirm'),
  overall('overall'),
  reason('reason');

  const V5SurveyQuestion(this.code);
  final String code;
}

enum V5CompareChoice {
  oldUi('old'),
  newUi('new'),
  same('same'),
  unsure('unsure');

  const V5CompareChoice(this.code);
  final String code;
}

enum V5OverallChoice {
  keepNew('keep_new'),
  newIfImproved('new_if_improved'),
  backToOld('back_to_old');

  const V5OverallChoice(this.code);
  final String code;
}

/// Centralized thresholds and limits for the v5 feedback surveys.
abstract final class V5SurveyConfig {
  static const homeMinElapsed = Duration(days: 4);
  static const homeMinActiveDays = 2;
  static const homeMinViewedDetails = 3;
  static const maxTrackedDetailIds = 3;
  static const writeMinPublishedNotices = 1;
  static const dismissCooldown = Duration(days: 4);
  static const maxDismissCount = 2;
  static const maxCommentLength = 200;
}

/// Immutable snapshot of device-stored v5 usage and survey progress used by
/// [V5SurveyPolicy].
class V5SurveySnapshot {
  const V5SurveySnapshot({
    this.v5FirstEnabledAt,
    this.v5ActiveDays = 0,
    this.v5LastActiveDate,
    this.viewedDetailIds = const [],
    this.publishedNoticeCount = 0,
    this.homeDismissCount = 0,
    this.homeLastDismissedAt,
    this.homeCompleted = false,
    this.writeDismissCount = 0,
    this.writeLastDismissedAt,
    this.writeCompleted = false,
    this.revertShown = false,
    this.lastBannerActionDate,
  });

  final DateTime? v5FirstEnabledAt;
  final int v5ActiveDays;
  final String? v5LastActiveDate;
  final List<int> viewedDetailIds;
  final int publishedNoticeCount;
  final int homeDismissCount;
  final DateTime? homeLastDismissedAt;
  final bool homeCompleted;
  final int writeDismissCount;
  final DateTime? writeLastDismissedAt;
  final bool writeCompleted;
  final bool revertShown;
  final String? lastBannerActionDate;

  int dismissCountFor(V5SurveyType survey) => switch (survey) {
    V5SurveyType.home => homeDismissCount,
    V5SurveyType.write => writeDismissCount,
    V5SurveyType.revert => 0,
  };

  DateTime? lastDismissedAtFor(V5SurveyType survey) => switch (survey) {
    V5SurveyType.home => homeLastDismissedAt,
    V5SurveyType.write => writeLastDismissedAt,
    V5SurveyType.revert => null,
  };

  bool isCompleted(V5SurveyType survey) => switch (survey) {
    V5SurveyType.home => homeCompleted,
    V5SurveyType.write => writeCompleted,
    V5SurveyType.revert => revertShown,
  };
}

/// Pure, widget-free eligibility and metrics logic for v5 surveys.
abstract final class V5SurveyPolicy {
  static String localDateKey(DateTime time) {
    final local = time.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Elapsed whole days since v5 was first enabled on this device.
  static int v5Days(V5SurveySnapshot state, DateTime now) {
    final first = state.v5FirstEnabledAt;
    if (first == null) return 0;
    return math.max(0, now.difference(first).inDays);
  }

  /// 1-based presentation cycle (`1` before any dismiss, `2` after 1 dismiss).
  static int bannerShowCount(V5SurveySnapshot state, V5SurveyType survey) =>
      state.dismissCountFor(survey) + 1;

  /// Whether the profile menu should display the write-feedback row.
  static bool canShowWriteProfileEntry(V5SurveySnapshot state) =>
      state.publishedNoticeCount >= V5SurveyConfig.writeMinPublishedNotices;

  static bool _passesCommonBannerGate(
    V5SurveySnapshot state, {
    required V5SurveyType survey,
    required bool useV5,
    required DateTime now,
  }) {
    if (!useV5) return false;
    if (state.isCompleted(survey)) return false;
    if (state.lastBannerActionDate == localDateKey(now)) return false;

    final dismissCount = state.dismissCountFor(survey);
    if (dismissCount >= V5SurveyConfig.maxDismissCount) return false;
    if (dismissCount == 0) return true;

    final lastDismissed = state.lastDismissedAtFor(survey);
    if (lastDismissed == null) return false;
    return now.difference(lastDismissed) >= V5SurveyConfig.dismissCooldown;
  }

  static bool isHomeBannerEligible(
    V5SurveySnapshot state, {
    required bool useV5,
    required DateTime now,
  }) {
    if (!_passesCommonBannerGate(
      state,
      survey: V5SurveyType.home,
      useV5: useV5,
      now: now,
    )) {
      return false;
    }
    final first = state.v5FirstEnabledAt;
    if (first == null) return false;
    if (now.difference(first) < V5SurveyConfig.homeMinElapsed) return false;
    if (state.v5ActiveDays < V5SurveyConfig.homeMinActiveDays) return false;
    if (state.viewedDetailIds.length < V5SurveyConfig.homeMinViewedDetails) {
      return false;
    }
    return true;
  }

  static bool isWriteBannerEligible(
    V5SurveySnapshot state, {
    required bool useV5,
    required DateTime now,
  }) {
    if (!_passesCommonBannerGate(
      state,
      survey: V5SurveyType.write,
      useV5: useV5,
      now: now,
    )) {
      return false;
    }
    return state.publishedNoticeCount >=
        V5SurveyConfig.writeMinPublishedNotices;
  }

  /// Resolves the single banner to display on V5FeedPage's 'All' tab, or
  /// `null` when none should be shown. `v5_write` takes precedence over
  /// `v5_home` when both are eligible.
  static V5SurveyType? activeBanner(
    V5SurveySnapshot state, {
    required bool useV5,
    required DateTime now,
  }) {
    if (isWriteBannerEligible(state, useV5: useV5, now: now)) {
      return V5SurveyType.write;
    }
    if (isHomeBannerEligible(state, useV5: useV5, now: now)) {
      return V5SurveyType.home;
    }
    return null;
  }

  /// Trims a free-text comment and limits it to [V5SurveyConfig.maxCommentLength]
  /// characters. Returns `null` when empty so analytics omits the property.
  static String? normalizeComment(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final chars = trimmed.characters;
    if (chars.length <= V5SurveyConfig.maxCommentLength) return trimmed;
    return chars.take(V5SurveyConfig.maxCommentLength).toString();
  }
}
