import 'dart:io';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_group_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';

part 'notice_write_draft_entity.freezed.dart';

@freezed
sealed class NoticeWriteDraftEntity with _$NoticeWriteDraftEntity {
  const NoticeWriteDraftEntity._();

  const factory NoticeWriteDraftEntity({
    @Default({}) Map<Language, String> titles,
    @Default({}) Map<Language, String> bodies,
    @Default([]) List<File> images,
    @Default(false) bool aiTranslated,
    NoticeType? type,
    @Default([]) List<String> tags,
    DateTime? deadline,
    NoticeGroupEntity? group,
    @Default({}) Map<Language, String> additionalContent,
    int? publishedNoticeId,
  }) = _NoticeWriteDraftEntity;

  bool get isValid =>
      (!titles.empty(Language.ko)) &&
      (!bodies.empty(Language.ko)) &&
      type != null;
  bool get hasContents =>
      Language.values.any(
        (lang) => !titles.empty(lang) || !bodies.empty(lang),
      ) ||
      images.isNotEmpty;
}

extension _LanguageContentX on Map<Language, String> {
  bool empty(Language locale) => !containsKey(locale) || this[locale]!.isEmpty;
}
