import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/event_type.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';

import '../../domain/repositories/analytics_repository.dart';

@lazySingleton
class FirebaseAnalyticsRepository implements AnalyticsRepository {
  FirebaseAnalyticsRepository() : _eventLogger = null;

  @visibleForTesting
  FirebaseAnalyticsRepository.forTesting(this._eventLogger);

  static final _analytics = FirebaseAnalytics.instance;
  final void Function(String name, Map<String, Object> parameters)?
  _eventLogger;

  @override
  void logChangeUser(UserEntity? user) {
    _analytics
      ..setUserId(id: user?.uuid)
      ..setUserProperty(name: 'studentId', value: user?.studentId)
      ..setUserProperty(name: 'email', value: user?.email);
  }

  @override
  void logScreen(String screenName) {
    _analytics.logScreenView(screenName: screenName);
  }

  @override
  void logEvent(EventType type, AnalyticsEvent event) {
    final name = '${type.name}_${event.name}';
    final raw = Map<String, Object>.from(event.parameters);
    // Keep free-text survey comments in Amplitude only; omit from Firebase.
    if (event.name.startsWith('survey_')) {
      raw.remove('comment');
    }
    final params = raw.map<String, Object>(
      (key, value) => MapEntry(
        key,
        switch (value) {
          String() || num() => value,
          bool() => value ? 1 : 0,
          Iterable() => value.join(','),
          _ => value.toString(),
        },
      ),
    );
    if (_eventLogger case final logger?) {
      logger(name, params);
      return;
    }
    _analytics.logEvent(name: name, parameters: params);
  }
}
