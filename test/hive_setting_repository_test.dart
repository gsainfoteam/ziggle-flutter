import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/user/data/models/setting_model.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';
import 'package:ziggle/hive/hive_registrar.g.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late HiveSettingRepository repo;

  setUpAll(() => Hive.registerAdapters());

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ziggle_setting_test');
    Hive.init(dir.path);
    repo = HiveSettingRepository();
    await repo.init();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await dir.delete(recursive: true);
  });

  test('v5 is opt-in and survives reopening the settings box', () async {
    expect(repo.useV5, isFalse);
    await repo.setUseV5(true);
    await repo.setLanguage(Language.ko);
    await Hive.close();
    repo = HiveSettingRepository();
    await repo.init();
    expect(repo.useV5, isTrue);
    await repo.setUseV5(false);
    expect(await repo.getLanguage(), Language.ko);
    await Hive.close();
    repo = HiveSettingRepository();
    await repo.init();
    expect(repo.useV5, isFalse);
  });

  test('returns null when no language is saved', () async {
    expect(await repo.getLanguage(), isNull);
  });

  test('returns the saved language', () async {
    await repo.setLanguage(Language.en);
    expect(await repo.getLanguage(), Language.en);
  });

  test('returns null for a stored locale that has no Language', () async {
    await Hive.box<SettingModel>('_ziggle_3_setting')
        .put('_ziggle_3_setting', const SettingModel(language: 'jp'));
    expect(await repo.getLanguage(), isNull);
  });
}
