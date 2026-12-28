import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/modules/core/data/dio/ziggle_dio.dart';
import 'package:ziggle/app/modules/notices/data/data_sources/remote/notice_api.dart';
import 'package:ziggle/app/modules/notices/data/enums/notice_my.dart';
import 'package:ziggle/app/modules/notices/data/models/get_notices_query_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_model.dart';
import 'package:ziggle/app/modules/notices/data/repositories/mock_notice_repository.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';

class _Dio extends Fake implements ZiggleDio {
  @override
  final options = BaseOptions(baseUrl: 'https://example.org/');
  late RequestOptions lastRequest;

  @override
  Future<Response<T>> fetch<T>(RequestOptions options) async {
    lastRequest = options;
    return Response<T>(
      requestOptions: options,
      data: options.method == 'GET'
          ? <String, dynamic>{'list': [], 'total': 0} as T
          : null,
    );
  }
}

void main() {
  test(
    'mock bookmark state stays consistent across list and detail reads',
    () async {
      final repo = MockNoticeRepository();
      final notices = (await repo.getNotices()).list;
      final ids = notices.map((notice) => notice.id).toList();
      expect(ids.toSet(), hasLength(notices.length));

      final id = ids[1];
      await repo.setBookmark(id, true);
      final saved = await repo.getBookmarks();
      expect(saved.total, 1);
      expect(saved.list.single.id, id);
      expect(saved.list.single.isBookmarked, isTrue);
      expect((await repo.getBookmarks(offset: 1)).list, isEmpty);

      final reloaded = (await repo.getNotices()).list;
      expect(reloaded.map((notice) => notice.id), ids);
      expect(reloaded.where((notice) => notice.isBookmarked).single.id, id);
      for (final notice in reloaded) {
        final detail = await repo.getNotice(notice.id);
        expect(detail.titles, notice.titles);
        expect(detail.isBookmarked, notice.id == id);
      }

      await repo.setBookmark(id, false);
      expect((await repo.getBookmarks()).list, isEmpty);
      expect((await repo.getNotice(id)).isBookmarked, isFalse);
      expect(
        (await repo.getNotices()).list.any((notice) => notice.isBookmarked),
        isFalse,
      );
    },
  );

  test(
    'bookmark requests use the notice endpoint and a JSON boolean',
    () async {
      final dio = _Dio();
      final api = NoticeApi(dio);
      for (final value in [true, false]) {
        await api.setBookmark(7, value);
        expect(dio.lastRequest.method, 'PATCH');
        expect(dio.lastRequest.uri.path, '/notice/7/bookmark');
        expect(dio.lastRequest.data, {'bookmarked': value});
      }
      await api.getNotices(
        const GetNoticesQueryModel(my: NoticeMy.bookmarked, offset: 10),
      );
      expect(dio.lastRequest.uri.queryParameters, {
        'my': 'bookmarked',
        'offset': '10',
      });
    },
  );

  test('old responses default to unsaved, reactions preserve bookmarks', () {
    final json = <String, dynamic>{
      'id': 1,
      'views': 0,
      'title': 'Title',
      'content': 'Body',
      'author': {'name': 'A', 'uuid': 'a'},
      'category': 'ETC',
      'reactions': [],
      'createdAt': '2026-12-01',
      'publishedAt': '2026-12-01',
    };
    expect(NoticeModel.fromJson(json).isBookmarked, isFalse);
    final NoticeEntity saved = NoticeModel.fromJson({
      ...json,
      'isBookmarked': true,
    });
    expect(saved.addReaction(NoticeReaction.like).isBookmarked, isTrue);
    expect(saved.copyWith(isBookmarked: false).isBookmarked, isFalse);
  });
}
