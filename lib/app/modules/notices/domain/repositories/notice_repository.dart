import 'dart:io';

import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_group_entity.dart';

import '../entities/notice_entity.dart';
import '../entities/notice_list_entity.dart';
import '../enums/notice_type.dart';

abstract class NoticeRepository {
  Future<NoticeListEntity> getNotices({
    int? offset,
    int? limit,
    String? search,
    List<String> tags = const [],
    NoticeType type = NoticeType.all,
    String? groupId,
    String? authorId,
  });

  Future<NoticeEntity> getNotice(
    int id, {
    bool isViewed = false,
    bool getAllLanguages = false,
    Language? lang,
  });

  Future<NoticeListEntity> getBookmarks({int offset = 0});
  Future<void> setBookmark(int id, bool bookmarked);

  Future<NoticeEntity> addReaction(int id, String emoji);
  Future<NoticeEntity> removeReaction(int id, String emoji);

  Future<NoticeEntity> write({
    required String title,
    required String content,
    DateTime? deadline,
    required NoticeType type,
    List<String> tags = const [],
    List<File> images = const [],
    List<File> documents = const [],
    NoticeGroupEntity? group,
  });
  Future<NoticeEntity> modify({
    required int id,
    required String content,
    DateTime? deadline,
    Language lang = Language.ko,
  });
  Future<void> deleteNotice(int id);
  Future<NoticeEntity> sendNotification(int id);
  Future<NoticeEntity> addAdditionalContent({
    required int id,
    required String content,
    DateTime? deadline,
  });
  Future<NoticeEntity> writeForeign({
    required int id,
    String? title,
    required String content,
    required int contentId,
    required Language lang,
    DateTime? deadline,
  });
}
