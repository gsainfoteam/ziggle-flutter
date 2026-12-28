import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';
import 'package:injectable/injectable.dart';
import 'package:ziggle/app/modules/common/domain/v5_survey_config.dart';

import '../models/v5_survey_state_model.dart';

@singleton
class V5SurveyRepository extends ChangeNotifier {
  V5SurveyRepository()
    : _now = DateTime.now,
      _inMemory = false,
      _openBox = Hive.openBox<V5SurveyStateModel>;

  @visibleForTesting
  V5SurveyRepository.withClock(
    this._now, {
    Future<Box<V5SurveyStateModel>> Function(String)? openBox,
  }) : _inMemory = false,
       _openBox = openBox ?? Hive.openBox<V5SurveyStateModel>;

  @visibleForTesting
  V5SurveyRepository.inMemory({
    DateTime Function()? now,
    V5SurveyStateModel initial = const V5SurveyStateModel(),
  }) : _now = now ?? DateTime.now,
       _inMemory = true,
       _openBox = Hive.openBox<V5SurveyStateModel>,
       _memoryData = initial;

  static const _boxKey = '_ziggle_v5_survey';
  Box<V5SurveyStateModel>? _box;
  bool _inMemory;
  final Future<Box<V5SurveyStateModel>> Function(String) _openBox;
  V5SurveyStateModel _memoryData = const V5SurveyStateModel();
  final DateTime Function() _now;

  @visibleForTesting
  bool get isInMemory => _inMemory;

  /// Transient in-memory flag set right when the user toggles v5 OFF from the
  /// profile screen, consumed once the legacy home shell mounts.
  bool _pendingRevertPrompt = false;

  /// Session-scoped deduplication for `view_survey_banner` exposures so
  /// rebuilding or recreating the banner slot across category tab switches
  /// does not emit duplicate exposure events for the same `(survey, showCount)`.
  final _loggedBannerExposures = <(V5SurveyType, int)>{};

  /// Claims the exposure for `(survey, showCount)` in the current session,
  /// returning `true` only on the first call for that pair.
  bool claimBannerExposure(V5SurveyType survey, int showCount) =>
      _loggedBannerExposures.add((survey, showCount));

  V5SurveyStateModel get _data => _inMemory
      ? _memoryData
      : (_box?.get(_boxKey) ?? const V5SurveyStateModel());

  V5SurveySnapshot get snapshot => _data.toSnapshot();

  DateTime get now => _now();

  @PostConstruct(preResolve: true)
  Future<void> init() async {
    if (_inMemory) return;
    try {
      _box = await _openBox(_boxKey);
    } catch (e, st) {
      _box = null;
      _inMemory = true;
      debugPrint(
        'V5SurveyRepository: failed to open Hive box, falling back to in-memory state: $e',
      );
      if (kReleaseMode && Firebase.apps.isNotEmpty) {
        try {
          unawaited(
            FirebaseCrashlytics.instance.recordError(
              e,
              st,
              reason: 'Failed to open V5SurveyRepository Hive box',
              fatal: false,
            ),
          );
        } catch (_) {}
      }
    }
  }

  Future<void> _save(V5SurveyStateModel next) async {
    if (next == _data) return;
    if (_inMemory || _box == null) {
      _memoryData = next;
    } else {
      await _box!.put(_boxKey, next);
    }
    notifyListeners();
  }

  /// Records app launch or foreground resume while v5 is active.
  ///
  /// Sets `v5FirstEnabledAt` on first observation (including existing v5 users
  /// updating into this build) and increments `v5ActiveDays` at most once per
  /// local calendar date.
  Future<void> recordV5Session({required bool useV5}) async {
    if (!useV5) return;
    final currentNow = _now();
    final today = V5SurveyPolicy.localDateKey(currentNow);
    final current = _data;
    final nextFirstEnabledMs =
        current.v5FirstEnabledAtMs ?? currentNow.millisecondsSinceEpoch;
    final sameDay = current.v5LastActiveDate == today;
    final next = current.copyWith(
      v5FirstEnabledAtMs: nextFirstEnabledMs,
      v5ActiveDays: sameDay ? current.v5ActiveDays : current.v5ActiveDays + 1,
      v5LastActiveDate: today,
    );
    await _save(next);
  }

  /// Records a distinct notice detail opened in v5 (capped at
  /// [V5SurveyConfig.maxTrackedDetailIds] stored IDs).
  Future<void> recordViewedDetail(int noticeId) async {
    final current = _data;
    if (current.viewedDetailIds.length >= V5SurveyConfig.maxTrackedDetailIds) {
      return;
    }
    if (current.viewedDetailIds.contains(noticeId)) return;
    await _save(
      current.copyWith(viewedDetailIds: [...current.viewedDetailIds, noticeId]),
    );
  }

  /// Records a newly published notice created in v5 (excludes edits,
  /// additional notices, and adding English translations).
  Future<void> recordPublishedNotice() async {
    final current = _data;
    await _save(
      current.copyWith(publishedNoticeCount: current.publishedNoticeCount + 1),
    );
  }

  /// Records a banner dismissal (× tap or closing a sheet opened from banner).
  Future<void> recordBannerDismissed(V5SurveyType survey) async {
    if (survey == V5SurveyType.revert) return;
    final currentNow = _now();
    final today = V5SurveyPolicy.localDateKey(currentNow);
    final current = _data;
    final next = switch (survey) {
      V5SurveyType.home => current.copyWith(
        homeDismissCount: current.homeDismissCount + 1,
        homeLastDismissedAtMs: currentNow.millisecondsSinceEpoch,
        lastBannerActionDate: today,
      ),
      V5SurveyType.write => current.copyWith(
        writeDismissCount: current.writeDismissCount + 1,
        writeLastDismissedAtMs: currentNow.millisecondsSinceEpoch,
        lastBannerActionDate: today,
      ),
      V5SurveyType.revert => current,
    };
    await _save(next);
  }

  /// Records survey completion. Hides the corresponding banner and suppresses
  /// other banners for the remainder of the current local day.
  Future<void> recordSurveyCompleted(V5SurveyType survey) async {
    final today = V5SurveyPolicy.localDateKey(_now());
    final current = _data;
    final next = switch (survey) {
      V5SurveyType.home => current.copyWith(
        homeCompleted: true,
        lastBannerActionDate: today,
      ),
      V5SurveyType.write => current.copyWith(
        writeCompleted: true,
        lastBannerActionDate: today,
      ),
      V5SurveyType.revert => current.copyWith(revertShown: true),
    };
    await _save(next);
  }

  /// Marks that the one-time revert survey has been shown on this device.
  Future<void> markRevertShown() async {
    final current = _data;
    if (current.revertShown) return;
    await _save(current.copyWith(revertShown: true));
  }

  /// Schedules the one-time revert survey to open once the legacy home shell
  /// appears, without blocking the UI mode switch.
  void scheduleRevertPromptIfNeeded() {
    if (_data.revertShown) return;
    _pendingRevertPrompt = true;
  }

  /// Returns `true` once if a revert survey is pending and has never been
  /// shown before.
  bool consumePendingRevertPrompt() {
    if (!_pendingRevertPrompt || _data.revertShown) {
      _pendingRevertPrompt = false;
      return false;
    }
    _pendingRevertPrompt = false;
    return true;
  }

  /// Non-release helper: sets device survey state so the `v5_home` banner is
  /// immediately eligible on the home 'All' tab while preserving write history
  /// (except `publishedNoticeCount`) and `revertShown`.
  Future<void> debugPrepareHomeBanner() async {
    _loggedBannerExposures.clear();
    final currentNow = _now();
    final current = _data;
    final next = V5SurveyStateModel(
      v5FirstEnabledAtMs: currentNow
          .subtract(V5SurveyConfig.homeMinElapsed)
          .millisecondsSinceEpoch,
      v5ActiveDays: V5SurveyConfig.homeMinActiveDays,
      v5LastActiveDate: V5SurveyPolicy.localDateKey(currentNow),
      viewedDetailIds: List<int>.generate(
        V5SurveyConfig.homeMinViewedDetails,
        (i) => -(i + 1),
      ),
      publishedNoticeCount: 0,
      homeDismissCount: 0,
      homeLastDismissedAtMs: null,
      homeCompleted: false,
      writeDismissCount: current.writeDismissCount,
      writeLastDismissedAtMs: current.writeLastDismissedAtMs,
      writeCompleted: current.writeCompleted,
      revertShown: current.revertShown,
      lastBannerActionDate: null,
    );
    await _save(next);
  }

  /// Non-release helper: resets all persisted survey state (including
  /// `revertShown`) to defaults and re-records the current v5 session when
  /// [useV5] is enabled.
  Future<void> debugResetAll({required bool useV5}) async {
    _loggedBannerExposures.clear();
    _pendingRevertPrompt = false;
    await _save(const V5SurveyStateModel());
    if (useV5) {
      await recordV5Session(useV5: true);
    }
  }

  V5SurveyType? activeBanner({required bool useV5}) =>
      V5SurveyPolicy.activeBanner(snapshot, useV5: useV5, now: _now());

  int v5Days() => V5SurveyPolicy.v5Days(snapshot, _now());

  int bannerShowCount(V5SurveyType survey) =>
      V5SurveyPolicy.bannerShowCount(snapshot, survey);

  bool get canShowWriteProfileEntry =>
      V5SurveyPolicy.canShowWriteProfileEntry(snapshot);

  bool isCompleted(V5SurveyType survey) => snapshot.isCompleted(survey);
}
