import 'package:amplitude_flutter/amplitude.dart';
import 'package:amplitude_flutter/configuration.dart';
import 'package:amplitude_flutter/events/base_event.dart';
import 'package:amplitude_flutter/events/identify.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:ziggle/app/modules/common/presentation/v5/ui_mode.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/event_type.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/values/strings.dart';

@lazySingleton
class AmplitudeAnalyticsRepository implements AnalyticsRepository {
  AmplitudeAnalyticsRepository() : _tracker = null, _useV5 = null;

  @visibleForTesting
  AmplitudeAnalyticsRepository.forTesting(
    this._tracker, {
    bool Function()? isV5,
  }) : _useV5 = isV5;

  late final _instance = Amplitude(
    Configuration(apiKey: Strings.amplitudeApiKey),
  );
  final void Function(BaseEvent event)? _tracker;
  final bool Function()? _useV5;

  String get _uiMode => (_useV5?.call() ?? UiMode.useV5) ? 'v5' : 'legacy';

  void _track(BaseEvent event) {
    final tracker = _tracker;
    if (tracker != null) {
      tracker(event);
      return;
    }
    _instance.track(event);
  }

  @override
  logChangeUser(UserEntity? user) {
    if (user == null) {
      _instance.setUserId(null);
      final identify = Identify();
      identify.clearAll();
      _instance.identify(identify);
      return;
    }
    _instance.setUserId(user.uuid);
    final identify = Identify();
    identify.set('studentId', user.studentId);
    identify.set('email', user.email);
    _instance.identify(identify);
  }

  @override
  logEvent(EventType type, AnalyticsEvent event) {
    _track(
      BaseEvent(
        '${type.name}_${event.name}',
        eventProperties: {
          ...event.parameters,
          'uiMode': _uiMode,
        },
      ),
    );
  }

  @override
  logScreen(String screenName) {
    _track(
      BaseEvent(
        'screen_view',
        eventProperties: {
          'screenName': screenName,
          'uiMode': _uiMode,
        },
      ),
    );
  }
}
