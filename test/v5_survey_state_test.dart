import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:ziggle/app/modules/common/domain/v5_survey_config.dart';
import 'package:ziggle/app/modules/user/data/models/setting_model.dart';
import 'package:ziggle/app/modules/user/data/models/v5_survey_state_model.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';
import 'package:ziggle/app/modules/user/data/repositories/v5_survey_repository.dart';
import 'package:ziggle/hive/hive_registrar.g.dart';

/// Writes a legacy v1 SettingModel record containing only fields 0..2
/// (language, developerOption, useV5 — before v5PromptShown or survey box).
class _LegacySettingWriter extends TypeAdapter<SettingModel> {
  @override
  final int typeId = 1;

  @override
  SettingModel read(BinaryReader reader) => throw UnimplementedError();

  @override
  void write(BinaryWriter writer, SettingModel obj) {
    writer
      ..writeByte(3)
      ..writeByte(0)
      ..write(obj.language)
      ..writeByte(1)
      ..write(obj.developerOption)
      ..writeByte(2)
      ..write(obj.useV5);
  }
}

/// Writes an older partial V5SurveyStateModel containing only fields 0..3.
class _LegacySurveyWriter extends TypeAdapter<V5SurveyStateModel> {
  @override
  final int typeId = 5;

  @override
  V5SurveyStateModel read(BinaryReader reader) => throw UnimplementedError();

  @override
  void write(BinaryWriter writer, V5SurveyStateModel obj) {
    writer
      ..writeByte(4)
      ..writeByte(0)
      ..write(obj.v5FirstEnabledAtMs)
      ..writeByte(1)
      ..write(obj.v5ActiveDays)
      ..writeByte(2)
      ..write(obj.v5LastActiveDate)
      ..writeByte(3)
      ..write(obj.viewedDetailIds);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('V5SurveyPolicy eligibility boundaries', () {
    final t0 = DateTime(2026, 12, 1, 9, 0);

    V5SurveySnapshot eligibleHomeBase() => V5SurveySnapshot(
      v5FirstEnabledAt: t0,
      v5ActiveDays: 2,
      viewedDetailIds: const [1, 2, 3],
    );

    test('v5_home elapsed time boundary: 3 days vs 4 days', () {
      final state = eligibleHomeBase();
      final day3 = t0.add(const Duration(days: 3, hours: 23, minutes: 59));
      final day4 = t0.add(const Duration(days: 4));

      expect(
        V5SurveyPolicy.activeBanner(state, useV5: true, now: day3),
        isNull,
      );
      expect(
        V5SurveyPolicy.activeBanner(state, useV5: true, now: day4),
        V5SurveyType.home,
      );
    });

    test('v5_home active days boundary: 1 day vs 2 days', () {
      final day4 = t0.add(const Duration(days: 4));
      final oneDay = V5SurveySnapshot(
        v5FirstEnabledAt: t0,
        v5ActiveDays: 1,
        viewedDetailIds: const [1, 2, 3],
      );
      final twoDays = eligibleHomeBase();

      expect(
        V5SurveyPolicy.activeBanner(oneDay, useV5: true, now: day4),
        isNull,
      );
      expect(
        V5SurveyPolicy.activeBanner(twoDays, useV5: true, now: day4),
        V5SurveyType.home,
      );
    });

    test('v5_home viewed details boundary: 2 vs 3 distinct ids (and compatible with stored 5 ids)', () {
      final day4 = t0.add(const Duration(days: 4));
      final twoDetails = V5SurveySnapshot(
        v5FirstEnabledAt: t0,
        v5ActiveDays: 2,
        viewedDetailIds: const [1, 2],
      );
      final threeDetails = eligibleHomeBase();
      final legacyFiveDetails = V5SurveySnapshot(
        v5FirstEnabledAt: t0,
        v5ActiveDays: 2,
        viewedDetailIds: const [1, 2, 3, 4, 5],
      );

      expect(
        V5SurveyPolicy.activeBanner(twoDetails, useV5: true, now: day4),
        isNull,
      );
      expect(
        V5SurveyPolicy.activeBanner(threeDetails, useV5: true, now: day4),
        V5SurveyType.home,
      );
      expect(
        V5SurveyPolicy.activeBanner(legacyFiveDetails, useV5: true, now: day4),
        V5SurveyType.home,
      );
    });

    test('dismiss cooldown boundary: 3 days vs 4 days after 1st dismiss (home & write)', () {
      final dismissedAt = DateTime(2026, 12, 10, 12, 0);
      final homeState = V5SurveySnapshot(
        v5FirstEnabledAt: t0,
        v5ActiveDays: 4,
        viewedDetailIds: const [1, 2, 3],
        homeDismissCount: 1,
        homeLastDismissedAt: dismissedAt,
        lastBannerActionDate: V5SurveyPolicy.localDateKey(dismissedAt),
      );
      final writeState = V5SurveySnapshot(
        v5FirstEnabledAt: t0,
        v5ActiveDays: 1,
        publishedNoticeCount: 1,
        writeDismissCount: 1,
        writeLastDismissedAt: dismissedAt,
        lastBannerActionDate: V5SurveyPolicy.localDateKey(dismissedAt),
      );

      final day3 = dismissedAt.add(
        const Duration(days: 3, hours: 23, minutes: 59),
      );
      final day4 = dismissedAt.add(const Duration(days: 4));

      expect(
        V5SurveyPolicy.activeBanner(homeState, useV5: true, now: day3),
        isNull,
      );
      expect(
        V5SurveyPolicy.activeBanner(homeState, useV5: true, now: day4),
        V5SurveyType.home,
      );
      expect(V5SurveyPolicy.bannerShowCount(homeState, V5SurveyType.home), 2);

      expect(
        V5SurveyPolicy.activeBanner(writeState, useV5: true, now: day3),
        isNull,
      );
      expect(
        V5SurveyPolicy.activeBanner(writeState, useV5: true, now: day4),
        V5SurveyType.write,
      );
      expect(V5SurveyPolicy.bannerShowCount(writeState, V5SurveyType.write), 2);
    });

    test('2 dismissals permanently hide the banner even after 30 days', () {
      final dismissedAt = DateTime(2026, 12, 10, 12, 0);
      final state = V5SurveySnapshot(
        v5FirstEnabledAt: t0,
        v5ActiveDays: 5,
        viewedDetailIds: const [1, 2, 3, 4, 5],
        homeDismissCount: 2,
        homeLastDismissedAt: dismissedAt,
      );

      expect(
        V5SurveyPolicy.activeBanner(
          state,
          useV5: true,
          now: dismissedAt.add(const Duration(days: 30)),
        ),
        isNull,
      );
    });

    test('v5_write needs 1 published notice with no duration requirement', () {
      final state = V5SurveySnapshot(
        v5FirstEnabledAt: t0,
        v5ActiveDays: 1,
        publishedNoticeCount: 1,
      );

      expect(
        V5SurveyPolicy.activeBanner(state, useV5: true, now: t0),
        V5SurveyType.write,
      );
      expect(
        V5SurveyPolicy.activeBanner(state, useV5: false, now: t0),
        isNull,
      );
    });

    test('when both eligible, v5_write wins and same-day action hides v5_home', () {
      final day10 = t0.add(const Duration(days: 10));
      final both = V5SurveySnapshot(
        v5FirstEnabledAt: t0,
        v5ActiveDays: 4,
        viewedDetailIds: const [1, 2, 3, 4, 5],
        publishedNoticeCount: 1,
      );

      expect(
        V5SurveyPolicy.activeBanner(both, useV5: true, now: day10),
        V5SurveyType.write,
      );

      // Dismissing write today hides home for the rest of today.
      final afterDismissToday = V5SurveySnapshot(
        v5FirstEnabledAt: t0,
        v5ActiveDays: 4,
        viewedDetailIds: const [1, 2, 3, 4, 5],
        publishedNoticeCount: 1,
        writeDismissCount: 1,
        writeLastDismissedAt: day10,
        lastBannerActionDate: V5SurveyPolicy.localDateKey(day10),
      );
      expect(
        V5SurveyPolicy.activeBanner(
          afterDismissToday,
          useV5: true,
          now: day10.add(const Duration(hours: 2)),
        ),
        isNull,
      );

      // Next local day: v5_home is now shown.
      final nextDay = DateTime(day10.year, day10.month, day10.day + 1, 8, 0);
      expect(
        V5SurveyPolicy.activeBanner(
          afterDismissToday,
          useV5: true,
          now: nextDay,
        ),
        V5SurveyType.home,
      );

      // Completing write today also hides home for the rest of today.
      final afterCompleteToday = V5SurveySnapshot(
        v5FirstEnabledAt: t0,
        v5ActiveDays: 4,
        viewedDetailIds: const [1, 2, 3, 4, 5],
        publishedNoticeCount: 1,
        writeCompleted: true,
        lastBannerActionDate: V5SurveyPolicy.localDateKey(day10),
      );
      expect(
        V5SurveyPolicy.activeBanner(
          afterCompleteToday,
          useV5: true,
          now: day10.add(const Duration(hours: 1)),
        ),
        isNull,
      );
      expect(
        V5SurveyPolicy.activeBanner(
          afterCompleteToday,
          useV5: true,
          now: nextDay,
        ),
        V5SurveyType.home,
      );
    });

    test('normalizeComment trims, omits empty, and caps at 200 characters', () {
      expect(V5SurveyPolicy.normalizeComment(null), isNull);
      expect(V5SurveyPolicy.normalizeComment('   \n\t  '), isNull);
      expect(V5SurveyPolicy.normalizeComment('  hello  '), 'hello');
      final longText = '가' * 250;
      expect(V5SurveyPolicy.normalizeComment(longText)?.length, 200);
    });
  });

  group('V5SurveyRepository Hive storage & legacy compatibility', () {
    late Directory dir;
    late DateTime currentNow;
    late V5SurveyRepository repo;

    setUp(() async {
      Hive.resetAdapters();
      Hive.registerAdapters();
      dir = await Directory.systemTemp.createTemp('ziggle_v5_survey_test');
      Hive.init(dir.path);
      currentNow = DateTime(2026, 12, 1, 10, 0);
      repo = V5SurveyRepository.withClock(() => currentNow);
      await repo.init();
    });

    tearDown(() async {
      await Hive.deleteFromDisk();
      await dir.delete(recursive: true);
    });

    test('records v5 session once per local day, caps detail ids at 3, and persists', () async {
      // Legacy mode does not record session.
      await repo.recordV5Session(useV5: false);
      expect(repo.snapshot.v5FirstEnabledAt, isNull);
      expect(repo.snapshot.v5ActiveDays, 0);

      // Existing v5 user without firstEnabledAt gets first run timestamp.
      await repo.recordV5Session(useV5: true);
      expect(repo.snapshot.v5FirstEnabledAt, currentNow);
      expect(repo.snapshot.v5ActiveDays, 1);

      // Foreground resume on same day does not double-count.
      currentNow = DateTime(2026, 12, 1, 22, 0);
      await repo.recordV5Session(useV5: true);
      expect(repo.snapshot.v5ActiveDays, 1);

      // Next local day increments active days and preserves firstEnabledAt.
      currentNow = DateTime(2026, 12, 2, 8, 0);
      await repo.recordV5Session(useV5: true);
      expect(repo.snapshot.v5FirstEnabledAt, DateTime(2026, 12, 1, 10, 0));
      expect(repo.snapshot.v5ActiveDays, 2);

      // Distinct detail ids capped at 3.
      for (final id in [10, 10, 11, 12, 13, 14]) {
        await repo.recordViewedDetail(id);
      }
      expect(repo.snapshot.viewedDetailIds, [10, 11, 12]);

      // Publish counter increments and persists across reopen.
      await repo.recordPublishedNotice();
      expect(repo.snapshot.publishedNoticeCount, 1);
      expect(repo.canShowWriteProfileEntry, isTrue);

      await Hive.close();
      repo = V5SurveyRepository.withClock(() => currentNow);
      await repo.init();

      expect(repo.snapshot.v5FirstEnabledAt, DateTime(2026, 12, 1, 10, 0));
      expect(repo.snapshot.v5ActiveDays, 2);
      expect(repo.snapshot.viewedDetailIds, [10, 11, 12]);
      expect(repo.snapshot.publishedNoticeCount, 1);
    });

    test('reads legacy SettingModel (fields 0..2) and partial V5SurveyStateModel without errors', () async {
      await Hive.close();

      // Write legacy binary records using hand-written older field counts.
      Hive.resetAdapters();
      Hive.registerAdapter(_LegacySettingWriter());
      Hive.registerAdapter(_LegacySurveyWriter());

      final legacySettingsBox = await Hive.openBox<SettingModel>(
        '_ziggle_3_setting',
      );
      await legacySettingsBox.put(
        '_ziggle_3_setting',
        const SettingModel(language: 'ko', developerOption: true, useV5: true),
      );
      final legacySurveyBox = await Hive.openBox<V5SurveyStateModel>(
        '_ziggle_v5_survey',
      );
      final firstSeen = DateTime(2026, 11, 20, 9, 0);
      await legacySurveyBox.put(
        '_ziggle_v5_survey',
        V5SurveyStateModel(
          v5FirstEnabledAtMs: firstSeen.millisecondsSinceEpoch,
          v5ActiveDays: 4,
          v5LastActiveDate: '2026-11-25',
          viewedDetailIds: const [1, 2, 3],
        ),
      );
      await Hive.close();

      // Reopen with real generated adapters.
      Hive.resetAdapters();
      Hive.registerAdapters();

      final settingRepo = HiveSettingRepository();
      await settingRepo.init();
      expect(settingRepo.useV5, isTrue);
      expect(settingRepo.v5PromptShown, isFalse);
      expect(await settingRepo.getDeveloperOption(), isTrue);

      final surveyRepo = V5SurveyRepository.withClock(() => currentNow);
      await surveyRepo.init();
      expect(surveyRepo.snapshot.v5FirstEnabledAt, firstSeen);
      expect(surveyRepo.snapshot.v5ActiveDays, 4);
      expect(surveyRepo.snapshot.viewedDetailIds, [1, 2, 3]);
      expect(surveyRepo.snapshot.publishedNoticeCount, 0);
      expect(surveyRepo.snapshot.homeDismissCount, 0);
      expect(surveyRepo.snapshot.homeCompleted, isFalse);
      expect(surveyRepo.snapshot.writeCompleted, isFalse);
      expect(surveyRepo.snapshot.revertShown, isFalse);
    });

    test('revert prompt schedules once and stays suppressed after markRevertShown', () async {
      expect(repo.consumePendingRevertPrompt(), isFalse);
      repo.scheduleRevertPromptIfNeeded();
      expect(repo.consumePendingRevertPrompt(), isTrue);
      expect(repo.consumePendingRevertPrompt(), isFalse);

      await repo.markRevertShown();
      repo.scheduleRevertPromptIfNeeded();
      expect(repo.consumePendingRevertPrompt(), isFalse);
    });

    test('debugPrepareHomeBanner overrides home blockers while preserving write history & revertShown, and debugResetAll clears everything', () async {
      // Seed worst-case state: 2 home dismissals, homeCompleted, same-day action,
      // publishedNoticeCount=1, write history, and revertShown=true.
      await repo.recordV5Session(useV5: true);
      await repo.recordPublishedNotice();
      await repo.recordBannerDismissed(V5SurveyType.write);
      await repo.recordSurveyCompleted(V5SurveyType.write);
      await repo.recordBannerDismissed(V5SurveyType.home);
      await repo.recordBannerDismissed(V5SurveyType.home);
      await repo.recordSurveyCompleted(V5SurveyType.home);
      await repo.markRevertShown();

      final writeDismissedAtBefore = repo.snapshot.writeLastDismissedAt;
      expect(writeDismissedAtBefore, isNotNull);
      expect(repo.snapshot.homeDismissCount, 2);
      expect(repo.snapshot.homeCompleted, isTrue);
      expect(repo.snapshot.lastBannerActionDate, isNotNull);
      expect(repo.snapshot.publishedNoticeCount, 1);
      expect(repo.snapshot.revertShown, isTrue);
      expect(repo.activeBanner(useV5: true), isNull);

      // 1) Prepare home banner immediately.
      await repo.debugPrepareHomeBanner();

      // Reopen Hive box to verify null fields were truly persisted as null.
      await Hive.close();
      repo = V5SurveyRepository.withClock(() => currentNow);
      await repo.init();

      expect(repo.activeBanner(useV5: true), V5SurveyType.home);
      expect(
        repo.snapshot.v5FirstEnabledAt,
        currentNow.subtract(V5SurveyConfig.homeMinElapsed),
      );
      expect(repo.snapshot.v5ActiveDays, V5SurveyConfig.homeMinActiveDays);
      expect(
        repo.snapshot.viewedDetailIds,
        hasLength(V5SurveyConfig.homeMinViewedDetails),
      );
      expect(repo.snapshot.viewedDetailIds.every((id) => id < 0), isTrue);
      expect(repo.snapshot.publishedNoticeCount, 0);
      expect(repo.snapshot.homeDismissCount, 0);
      expect(repo.snapshot.homeLastDismissedAt, isNull);
      expect(repo.snapshot.homeCompleted, isFalse);
      expect(repo.snapshot.lastBannerActionDate, isNull);
      // Preserved fields:
      expect(repo.snapshot.writeDismissCount, 1);
      expect(repo.snapshot.writeLastDismissedAt, writeDismissedAtBefore);
      expect(repo.snapshot.writeCompleted, isTrue);
      expect(repo.snapshot.revertShown, isTrue);

      // 2) Reset all survey state while v5 is enabled.
      currentNow = currentNow.add(const Duration(hours: 2));
      await repo.debugResetAll(useV5: true);

      await Hive.close();
      repo = V5SurveyRepository.withClock(() => currentNow);
      await repo.init();

      expect(repo.activeBanner(useV5: true), isNull);
      expect(repo.snapshot.revertShown, isFalse);
      expect(repo.snapshot.v5FirstEnabledAt, currentNow);
      expect(repo.snapshot.v5ActiveDays, 1);
      expect(repo.snapshot.viewedDetailIds, isEmpty);
      expect(repo.snapshot.publishedNoticeCount, 0);
      expect(repo.snapshot.homeDismissCount, 0);
      expect(repo.snapshot.homeLastDismissedAt, isNull);
      expect(repo.snapshot.homeCompleted, isFalse);
      expect(repo.snapshot.writeDismissCount, 0);
      expect(repo.snapshot.writeLastDismissedAt, isNull);
      expect(repo.snapshot.writeCompleted, isFalse);
      expect(repo.snapshot.lastBannerActionDate, isNull);

      // Reset while legacy UI is active leaves v5FirstEnabledAt null.
      await repo.debugResetAll(useV5: false);
      expect(repo.snapshot.v5FirstEnabledAt, isNull);
      expect(repo.snapshot.v5ActiveDays, 0);
    });

    test('falls back to in-memory state when opening the Hive box fails', () async {
      final fallbackRepo = V5SurveyRepository.withClock(
        () => currentNow,
        openBox: (_) => Future<Box<V5SurveyStateModel>>.error(
          HiveError('corrupted survey box'),
        ),
      );

      // Startup init must not throw.
      await fallbackRepo.init();
      expect(fallbackRepo.isInMemory, isTrue);

      // Reads and writes continue working in memory.
      await fallbackRepo.recordV5Session(useV5: true);
      await fallbackRepo.recordViewedDetail(101);
      await fallbackRepo.recordPublishedNotice();
      await fallbackRepo.recordSurveyCompleted(V5SurveyType.home);

      expect(fallbackRepo.snapshot.v5FirstEnabledAt, currentNow);
      expect(fallbackRepo.snapshot.v5ActiveDays, 1);
      expect(fallbackRepo.snapshot.viewedDetailIds, [101]);
      expect(fallbackRepo.snapshot.publishedNoticeCount, 1);
      expect(fallbackRepo.isCompleted(V5SurveyType.home), isTrue);
    });
  });
}
