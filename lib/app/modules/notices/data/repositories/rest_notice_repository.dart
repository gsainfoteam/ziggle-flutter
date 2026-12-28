import 'dart:io';

import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/notices/data/data_sources/remote/document_api.dart';
import 'package:ziggle/app/modules/notices/data/data_sources/remote/image_api.dart';
import 'package:ziggle/app/modules/notices/data/data_sources/remote/notice_api.dart';
import 'package:ziggle/app/modules/notices/data/data_sources/remote/tag_api.dart';
import 'package:ziggle/app/modules/notices/data/data_sources/remote/ziggle_group_api.dart';
import 'package:ziggle/app/modules/notices/data/enums/notice_my.dart';
import 'package:ziggle/app/modules/notices/data/enums/notice_to.dart';
import 'package:ziggle/app/modules/notices/data/models/create_additional_notice_model.dart';
import 'package:ziggle/app/modules/notices/data/models/create_foreign_notice_model.dart';
import 'package:ziggle/app/modules/notices/data/models/create_notice_model.dart';
import 'package:ziggle/app/modules/notices/data/models/get_notice_query_model.dart';
import 'package:ziggle/app/modules/notices/data/models/get_notices_query_model.dart';
import 'package:ziggle/app/modules/notices/data/models/modify_notice_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_content_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_model.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_group_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_list_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/tag_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_category.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_sort.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';

@Injectable(as: NoticeRepository)
class RestNoticeRepository implements NoticeRepository {
  final NoticeApi _api;
  final TagApi _tagApi;
  final ImageApi _imageApi;
  final DocumentApi _documentApi;
  final ZiggleGroupApi _groupApi;

  RestNoticeRepository(
    this._api,
    this._tagApi,
    this._imageApi,
    this._documentApi,
    this._groupApi,
  );

  @override
  Future<NoticeEntity> addAdditionalContent({
    required int id,
    required String content,
    DateTime? deadline,
  }) {
    return _api.addAdditionalContent(
      id,
      CreateAdditionalNoticeModel(
        body: content,
        deadline: deadline,
        to: NoticeTo.all,
      ),
    );
  }

  @override
  Future<NoticeListEntity> getBookmarks({int offset = 0}) =>
      _api.getNotices(
        GetNoticesQueryModel(
          offset: offset,
          my: NoticeMy.bookmarked,
          orderBy: NoticeSort.recent,
          lang: Language.getCurrentLanguage(),
        ),
      );

  @override
  Future<void> setBookmark(int id, bool bookmarked) =>
      _api.setBookmark(id, bookmarked);

  @override
  Future<NoticeEntity> addReaction(int id, String emoji) {
    return _api.addReaction(id, emoji);
  }

  @override
  Future<void> deleteNotice(int id) {
    return _api.deleteNotice(id);
  }

  @override
  Future<NoticeEntity> getNotice(
    int id, {
    bool isViewed = false,
    bool getAllLanguages = false,
    Language? lang,
  }) async {
    if (lang != null) {
      final notice = await _api.getNotice(
        id,
        GetNoticeQueryModel(lang: lang, isViewed: isViewed),
      );
      return notice.copyWith(
        addedTitles: {lang: notice.title},
        addedContents: {lang: notice.content},
      );
    }
    final current = Language.getCurrentLanguage();
    if (!getAllLanguages) {
      return _api.getNotice(
        id,
        GetNoticeQueryModel(lang: current, isViewed: isViewed),
      );
    }
    final errors = <Language, (Object, StackTrace)>{};
    final results = await Future.wait(
      Language.values.map((language) async {
        try {
          final item = await _api.getNotice(
            id,
            GetNoticeQueryModel(
              lang: language,
              isViewed: language == current ? isViewed : false,
            ),
          );
          return MapEntry<Language, NoticeModel?>(language, item);
        } catch (error, stackTrace) {
          if (language == current) rethrow;
          errors[language] = (error, stackTrace);
          return MapEntry<Language, NoticeModel?>(language, null);
        }
      }),
    );
    final byLang = <Language, NoticeModel>{
      for (final entry in results)
        if (entry.value != null) entry.key: entry.value!,
    };
    final primary = byLang[current]!;
    final langs = primary.langs;
    for (final language in langs) {
      if (errors[language] case (final error, final stackTrace)) {
        Error.throwWithStackTrace(error, stackTrace);
      }
    }
    final additional = <({int id, Language lang}), NoticeContentModel>{};
    for (final language in langs) {
      for (final item in byLang[language]?.additionalContents ?? const <NoticeContentModel>[]) {
        additional[(id: item.id, lang: item.lang)] = item;
      }
    }
    return primary.copyWith(
      langs: langs,
      addedTitles: {
        for (final language in langs)
          if (byLang[language] case final item?) language: item.title,
      },
      addedContents: {
        for (final language in langs)
          if (byLang[language] case final item?) language: item.content,
      },
      additionalContents: additional.isNotEmpty
          ? additional.values.toList()
          : primary.additionalContents,
    );
  }

  @override
  Future<NoticeListEntity> getNotices({
    int? offset,
    int? limit,
    String? search,
    List<String> tags = const [],
    NoticeType type = NoticeType.all,
    String? groupId,
    String? authorId,
  }) {
    return _api.getNotices(
      GetNoticesQueryModel(
        offset: offset,
        limit: limit,
        search: search,
        tags: tags,
        my: NoticeMy.fromType(type),
        orderBy: NoticeSort.fromType(type),
        lang: Language.getCurrentLanguage(),
        category: NoticeCategory.fromType(type),
        groupId: groupId,
        authorId: authorId,
      ),
    );
  }

  @override
  Future<NoticeEntity> modify({
    required int id,
    required String content,
    DateTime? deadline,
    Language lang = Language.ko,
  }) {
    return _api.modifyNotice(
      id,
      ModifyNoticeModel(body: content, deadline: deadline),
      lang == Language.ko ? null : lang.name,
    );
  }

  @override
  Future<NoticeEntity> removeReaction(int id, String emoji) {
    return _api.removeReaction(id, emoji);
  }

  Future<TagEntity> _createTag(String name) {
    return _tagApi.createTag(name);
  }

  Future<TagEntity?> _getTag(String name) async {
    try {
      return await _tagApi.findTag(name);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<String?> _getGroupsToken() async {
    try {
      final response = await _groupApi.getGroupToken();
      return response.groupsToken;
    } catch (e) {
      return null;
    }
  }

  @override
  Future<NoticeEntity> write({
    required String title,
    required String content,
    DateTime? deadline,
    required NoticeType type,
    List<String> tags = const [],
    List<File> images = const [],
    List<File> documents = const [],
    NoticeGroupEntity? group,
  }) async {
    final uploadedTags = await Future.wait(
      tags.map((tag) async {
        final existingTag = await _getTag(tag);
        return existingTag ?? await _createTag(tag);
      }),
    );
    final uploadedImages = images.isEmpty
        ? <String>[]
        : await _imageApi.uploadImages(images);
    final uploadedDocuments = documents.isEmpty
        ? <String>[]
        : await _documentApi.uploadDocuments(documents);

    final groupsToken = await _getGroupsToken();

    return _api.createNotice(
      CreateNoticeModel(
        title: title,
        body: content,
        deadline: deadline,
        category: NoticeCategory.fromType(type)!,
        tags: uploadedTags.map((tag) => tag.id).toList(),
        images: uploadedImages,
        documents: uploadedDocuments,
        groupId: group?.uuid,
      ),
      groupsToken,
    );
  }

  @override
  Future<NoticeEntity> writeForeign({
    required int id,
    String? title,
    required String content,
    required int contentId,
    required Language lang,
    DateTime? deadline,
  }) async {
    return _api.addForeign(
      id,
      contentId,
      CreateForeignNoticeModel(
        title: title,
        body: content,
        deadline: deadline,
        lang: lang,
      ),
    );
  }

  @override
  Future<NoticeEntity> sendNotification(int id) async {
    await _api.alarm(id);
    return _api.getNotice(
      id,
      GetNoticeQueryModel(lang: Language.getCurrentLanguage()),
    );
  }
}
