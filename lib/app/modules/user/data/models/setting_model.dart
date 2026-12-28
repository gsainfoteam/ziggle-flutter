import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:ziggle/gen/strings.g.dart';

part 'setting_model.freezed.dart';

@freezed
sealed class SettingModel with _$SettingModel {
  const SettingModel._();

  const factory SettingModel({
    required String language,
    @Default(false) bool developerOption,
    @Default(false) bool useV5,
    @Default(false) bool v5PromptShown,
  }) = _SettingModel;

  factory SettingModel.init() => SettingModel(
    language: AppLocaleUtils.findDeviceLocale().name,
    developerOption: false,
  );
}
