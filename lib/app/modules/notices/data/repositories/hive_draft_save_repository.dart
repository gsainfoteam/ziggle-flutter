import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:injectable/injectable.dart';
import 'package:ziggle/app/modules/core/domain/enums/api_channel.dart';
import 'package:ziggle/app/modules/core/domain/repositories/api_channel_repository.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_write_draft_model.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_write_draft_entity.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/draft_save_repository.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/modules/user/domain/repositories/user_repository.dart';

@Singleton(as: DraftSaveRepository, dispose: HiveDraftSaveRepository.dispose)
class HiveDraftSaveRepository implements DraftSaveRepository {
  static const _boxKey = '_ziggle_4_draft';
  static const _legacyDraftKey = '_ziggle_4_draft';

  final UserRepository _userRepository;
  final ApiChannelRepository _apiChannelRepository;
  late final Box<NoticeWriteDraftModel> _box;
  late final StreamSubscription<UserEntity?> _userSub;
  late final StreamSubscription<ApiChannel> _channelSub;
  String? _userUuid;
  late ApiChannel _channel;

  HiveDraftSaveRepository(this._userRepository, this._apiChannelRepository) {
    _channel = ApiChannel.values.firstWhere(
      (channel) => channel.ziggleBaseUrl == _apiChannelRepository.ziggleBaseUrl,
      orElse: ApiChannel.byMode,
    );
    _userSub = _userRepository.me.listen((user) {
      _userUuid = _validUuid(user);
    });
    _channelSub = _apiChannelRepository.channel.listen((channel) {
      _channel = channel;
    });
  }

  static Future<void> dispose(DraftSaveRepository instance) async {
    final repo = instance as HiveDraftSaveRepository;
    await repo._userSub.cancel();
    await repo._channelSub.cancel();
  }

  static String? _validUuid(UserEntity? user) {
    if (user == null || !user.hasConsented) return null;
    final uuid = user.uuid.trim();
    if (uuid.isEmpty || uuid == 'noconsent') return null;
    return uuid;
  }

  @visibleForTesting
  static String scopedKey({
    required ApiChannel channel,
    required String userUuid,
  }) => 'draft:${channel.name}:$userUuid';

  String? get _currentKey {
    final uuid = _userUuid;
    if (uuid == null) return null;
    return scopedKey(channel: _channel, userUuid: uuid);
  }

  @PostConstruct(preResolve: true)
  Future<void> init() async {
    try {
      _box = await Hive.openBox<NoticeWriteDraftModel>(_boxKey);
    } catch (_) {
      await Hive.deleteBoxFromDisk(_boxKey);
      _box = await Hive.openBox<NoticeWriteDraftModel>(_boxKey);
    }
    // Never auto-restore unowned drafts saved under the legacy shared key.
    if (_box.containsKey(_legacyDraftKey)) {
      await _box.delete(_legacyDraftKey);
    }
  }

  @override
  Future<void> deleteDraft() {
    final key = _currentKey;
    if (key == null) return Future<void>.value();
    return _box.delete(key);
  }

  @override
  Future<NoticeWriteDraftEntity?> getDraft() async {
    final key = _currentKey;
    if (key == null) return null;
    final draft = _box.get(key);
    if (draft == null) return null;
    return draft.toEntity();
  }

  @override
  Future<void> saveDraft(NoticeWriteDraftEntity draft) {
    final key = _currentKey;
    if (key == null) {
      return Future<void>.error(
        StateError('Cannot save a draft without a signed-in user.'),
      );
    }
    return _box.put(key, NoticeWriteDraftModel.fromEntity(draft));
  }
}
