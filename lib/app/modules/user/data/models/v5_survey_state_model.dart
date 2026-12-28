import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:ziggle/app/modules/common/domain/v5_survey_config.dart';

part 'v5_survey_state_model.freezed.dart';

@freezed
sealed class V5SurveyStateModel with _$V5SurveyStateModel {
  const V5SurveyStateModel._();

  const factory V5SurveyStateModel({
    int? v5FirstEnabledAtMs,
    @Default(0) int v5ActiveDays,
    String? v5LastActiveDate,
    @Default([]) List<int> viewedDetailIds,
    @Default(0) int publishedNoticeCount,
    @Default(0) int homeDismissCount,
    int? homeLastDismissedAtMs,
    @Default(false) bool homeCompleted,
    @Default(0) int writeDismissCount,
    int? writeLastDismissedAtMs,
    @Default(false) bool writeCompleted,
    @Default(false) bool revertShown,
    String? lastBannerActionDate,
  }) = _V5SurveyStateModel;

  static DateTime? _fromMs(int? ms) =>
      ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);

  V5SurveySnapshot toSnapshot() => V5SurveySnapshot(
    v5FirstEnabledAt: _fromMs(v5FirstEnabledAtMs),
    v5ActiveDays: v5ActiveDays,
    v5LastActiveDate: v5LastActiveDate,
    viewedDetailIds: viewedDetailIds,
    publishedNoticeCount: publishedNoticeCount,
    homeDismissCount: homeDismissCount,
    homeLastDismissedAt: _fromMs(homeLastDismissedAtMs),
    homeCompleted: homeCompleted,
    writeDismissCount: writeDismissCount,
    writeLastDismissedAt: _fromMs(writeLastDismissedAtMs),
    writeCompleted: writeCompleted,
    revertShown: revertShown,
    lastBannerActionDate: lastBannerActionDate,
  );
}
