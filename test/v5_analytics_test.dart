import 'package:amplitude_flutter/events/base_event.dart';
import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/v5/ui_mode.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/data/repositories/amplitude_analytics_repository.dart';
import 'package:ziggle/app/modules/core/data/repositories/firebase_analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/enums/event_type.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/strings.g.dart';

class _RecordingAnalytics implements AnalyticsRepository {
  final events = <(EventType, AnalyticsEvent)>[];

  @override
  void logChangeUser(UserEntity? user) {}

  @override
  void logEvent(EventType type, AnalyticsEvent event) {
    events.add((type, event));
  }

  @override
  void logScreen(String screenName) {}
}

class _Settings extends Fake implements HiveSettingRepository {
  @override
  bool useV5 = false;

  @override
  bool v5PromptShown = true;

  bool failSave = false;

  @override
  Future<void> setUseV5(bool enabled) async {
    if (failSave) throw StateError('save failed');
    useV5 = enabled;
  }
}

class _TestRouter extends RootStackRouter {
  @override
  List<AutoRoute> get routes => [
    AutoRoute(
      path: '/',
      page: PageInfo(
        FeedRoute.name,
        builder: (_) => const Scaffold(body: Text('HOME')),
      ),
    ),
  ];
}

void main() {
  group('AmplitudeAnalyticsRepository uiMode attachment', () {
    test('attaches uiMode v5/legacy to logEvent and logScreen without renaming', () {
      var v5 = true;
      final tracked = <BaseEvent>[];
      final repo = AmplitudeAnalyticsRepository.forTesting(
        tracked.add,
        isV5: () => v5,
      );

      repo.logEvent(EventType.pageview, const AnalyticsEvent.feed());
      repo.logScreen('FeedRoute');

      v5 = false;
      repo.logEvent(EventType.click, const AnalyticsEvent.notice(42));
      repo.logScreen('NoticeRoute');

      expect(tracked, hasLength(4));

      expect(tracked[0].eventType, 'pageview_feed');
      expect(tracked[0].eventProperties, {'uiMode': 'v5'});

      expect(tracked[1].eventType, 'screen_view');
      expect(tracked[1].eventProperties, {
        'screenName': 'FeedRoute',
        'uiMode': 'v5',
      });

      expect(tracked[2].eventType, 'click_notice');
      expect(tracked[2].eventProperties, {'id': 42, 'uiMode': 'legacy'});

      expect(tracked[3].eventType, 'screen_view');
      expect(tracked[3].eventProperties, {
        'screenName': 'NoticeRoute',
        'uiMode': 'legacy',
      });
    });
  });

  group('AnalyticsEvent survey & uiMode factories', () {
    test('produce exact snake_case names and omit null optional properties', () {
      final tracked = <BaseEvent>[];
      final repo = AmplitudeAnalyticsRepository.forTesting(
        tracked.add,
        isV5: () => true,
      );

      repo.logEvent(
        EventType.action,
        const AnalyticsEvent.uiModeChanged(to: 'v5', source: 'prompt'),
      );
      repo.logEvent(
        EventType.view,
        const AnalyticsEvent.surveyBanner(survey: 'v5_home', showCount: 1),
      );
      repo.logEvent(
        EventType.click,
        const AnalyticsEvent.surveyBannerDismiss(
          survey: 'v5_home',
          showCount: 2,
        ),
      );
      repo.logEvent(
        EventType.action,
        const AnalyticsEvent.surveyStarted(
          survey: 'v5_home',
          entry: 'banner',
          v5Days: 8,
          submissionId: 'sub-1',
        ),
      );
      repo.logEvent(
        EventType.action,
        const AnalyticsEvent.surveyAnswered(
          survey: 'v5_home',
          entry: 'banner',
          question: 'feed',
          choice: 'old',
          reasons: ['photo_small', 'unfamiliar'],
          oldFirst: true,
          v5Days: 8,
          submissionId: 'sub-1',
        ),
      );
      repo.logEvent(
        EventType.action,
        const AnalyticsEvent.surveyAnswered(
          survey: 'v5_home',
          entry: 'banner',
          question: 'overall',
          choice: 'keep_new',
          comment: '좋아요',
          v5Days: 8,
          submissionId: 'sub-1',
        ),
      );
      repo.logEvent(
        EventType.action,
        const AnalyticsEvent.surveyClosed(
          survey: 'v5_home',
          entry: 'banner',
          question: 'category',
          submissionId: 'sub-1',
        ),
      );
      repo.logEvent(
        EventType.action,
        const AnalyticsEvent.surveyCompleted(
          survey: 'v5_home',
          entry: 'banner',
          v5Days: 8,
          submissionId: 'sub-1',
        ),
      );

      expect(tracked.map((e) => e.eventType).toList(), [
        'action_ui_mode_changed',
        'view_survey_banner',
        'click_survey_banner_dismiss',
        'action_survey_started',
        'action_survey_answered',
        'action_survey_answered',
        'action_survey_closed',
        'action_survey_completed',
      ]);

      expect(tracked[0].eventProperties, {
        'to': 'v5',
        'source': 'prompt',
        'uiMode': 'v5',
      });
      expect(tracked[1].eventProperties, {
        'survey': 'v5_home',
        'showCount': 1,
        'uiMode': 'v5',
      });
      expect(tracked[2].eventProperties, {
        'survey': 'v5_home',
        'showCount': 2,
        'uiMode': 'v5',
      });
      expect(tracked[3].eventProperties, {
        'survey': 'v5_home',
        'entry': 'banner',
        'v5Days': 8,
        'submissionId': 'sub-1',
        'uiMode': 'v5',
      });
      expect(tracked[4].eventProperties, {
        'survey': 'v5_home',
        'entry': 'banner',
        'question': 'feed',
        'choice': 'old',
        'reasons': ['photo_small', 'unfamiliar'],
        'oldFirst': true,
        'v5Days': 8,
        'submissionId': 'sub-1',
        'uiMode': 'v5',
      });
      expect(tracked[4].eventProperties!.containsKey('comment'), isFalse);

      expect(tracked[5].eventProperties, {
        'survey': 'v5_home',
        'entry': 'banner',
        'question': 'overall',
        'choice': 'keep_new',
        'comment': '좋아요',
        'v5Days': 8,
        'submissionId': 'sub-1',
        'uiMode': 'v5',
      });
      expect(tracked[5].eventProperties!.containsKey('reasons'), isFalse);
      expect(tracked[5].eventProperties!.containsKey('oldFirst'), isFalse);

      expect(tracked[6].eventProperties, {
        'survey': 'v5_home',
        'entry': 'banner',
        'question': 'category',
        'submissionId': 'sub-1',
        'uiMode': 'v5',
      });
      expect(tracked[7].eventProperties, {
        'survey': 'v5_home',
        'entry': 'banner',
        'v5Days': 8,
        'submissionId': 'sub-1',
        'uiMode': 'v5',
      });
    });

    test(
      'FirebaseAnalyticsRepository strips free-text comment from survey events while Amplitude keeps it',
      () {
        final fbEvents = <(String, Map<String, Object>?)>[];
        final fbRepo = FirebaseAnalyticsRepository.forTesting(
          (name, params) => fbEvents.add((name, params)),
        );
        final ampEvents = <BaseEvent>[];
        final ampRepo = AmplitudeAnalyticsRepository.forTesting(
          ampEvents.add,
          isV5: () => true,
        );

        const surveyEvent = AnalyticsEvent.surveyAnswered(
          survey: 'v5_home',
          entry: 'banner',
          question: 'overall',
          choice: 'keep_new',
          comment: '연락처 010-1234-5678',
          v5Days: 5,
          submissionId: 'sub-pii',
        );

        fbRepo.logEvent(EventType.action, surveyEvent);
        ampRepo.logEvent(EventType.action, surveyEvent);

        expect(fbEvents, hasLength(1));
        expect(fbEvents.single.$1, 'action_survey_answered');
        expect(fbEvents.single.$2, {
          'survey': 'v5_home',
          'entry': 'banner',
          'question': 'overall',
          'choice': 'keep_new',
          'v5Days': 5,
          'submissionId': 'sub-pii',
        });
        expect(fbEvents.single.$2!.containsKey('comment'), isFalse);

        // Amplitude preserves comment as requested.
        expect(ampEvents.single.eventProperties?['comment'], '연락처 010-1234-5678');
      },
    );
  });

  group('UiMode.change analytics', () {
    late _Settings settings;
    late _RecordingAnalytics analytics;

    setUp(() async {
      await sl.reset();
      await LocaleSettings.setLocale(AppLocale.ko);
      settings = _Settings();
      analytics = _RecordingAnalytics();
      sl
        ..registerSingleton<HiveSettingRepository>(settings)
        ..registerSingleton<AnalyticsRepository>(analytics);
    });

    tearDown(() async => sl.reset());

    testWidgets('logs action_ui_mode_changed only after setUseV5 succeeds', (
      tester,
    ) async {
      final router = _TestRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp.router(routerConfig: router.config()),
        ),
      );
      await tester.pumpAndSettle();

      final ctx = tester.element(find.text('HOME'));

      // Failed save emits no event.
      settings.failSave = true;
      await UiMode.change(ctx, true, source: UiModeChangeSource.prompt);
      await tester.pumpAndSettle();
      expect(analytics.events, isEmpty);

      // Successful save emits action_ui_mode_changed with to & source.
      settings.failSave = false;
      await UiMode.change(ctx, true, source: UiModeChangeSource.prompt);
      await tester.pumpAndSettle();
      expect(analytics.events, hasLength(1));
      expect(analytics.events[0].$1, EventType.action);
      expect(analytics.events[0].$2.name, 'ui_mode_changed');
      expect(analytics.events[0].$2.parameters, {
        'to': 'v5',
        'source': 'prompt',
      });

      // Same mode is a no-op.
      await UiMode.change(ctx, true, source: UiModeChangeSource.profile);
      expect(analytics.events, hasLength(1));

      // Reverting to legacy logs to: legacy, source: profile.
      await UiMode.change(
        tester.element(find.text('HOME')),
        false,
        source: UiModeChangeSource.profile,
      );
      await tester.pumpAndSettle();
      expect(analytics.events, hasLength(2));
      expect(analytics.events[1].$2.parameters, {
        'to': 'legacy',
        'source': 'profile',
      });
    });
  });
}
