import 'package:hive_ce/hive.dart';
import 'package:injectable/injectable.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/user/domain/repositories/developer_option_repository.dart';

import '../../domain/repositories/language_setting_repository.dart';
import '../models/setting_model.dart';

@singleton
class HiveSettingRepository
    implements LanguageSettingRepository, DeveloperOptionRepository {
  static const _boxKey = '_ziggle_3_setting';
  late final Box<SettingModel> _box;
  SettingModel get _data => _box.get(_boxKey) ?? SettingModel.init();

  @PostConstruct(preResolve: true)
  Future<void> init() async {
    _box = await Hive.openBox(_boxKey);
  }

  bool get useV5 => _data.useV5;

  Future<void> setUseV5(bool enabled) => _box.put(
    _boxKey,
    _data.copyWith(
      useV5: enabled,
      v5PromptShown: enabled ? true : _data.v5PromptShown,
    ),
  );

  bool get v5PromptShown => _data.v5PromptShown;

  Future<void> setV5PromptShown(bool shown) =>
      _box.put(_boxKey, _data.copyWith(v5PromptShown: shown));

  @override
  Future<Language?> getLanguage() async {
    return Language.values.asNameMap()[_box.get(_boxKey)?.language];
  }

  @override
  Future<void> setLanguage(Language language) async {
    await _box.put(_boxKey, _data.copyWith(language: language.name));
  }

  @override
  Future<bool> getDeveloperOption() async {
    return _data.developerOption;
  }

  @override
  Future<void> setDeveloperOption(bool value) {
    return _box.put(_boxKey, _data.copyWith(developerOption: value));
  }
}
