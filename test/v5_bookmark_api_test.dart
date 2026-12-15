import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/modules/core/data/dio/ziggle_dio.dart';
import 'package:ziggle/app/modules/notices/data/data_sources/remote/notice_api.dart';
import 'package:ziggle/app/modules/notices/data/enums/notice_my.dart';
import 'package:ziggle/app/modules/notices/data/models/get_notices_query_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_model.dart';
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
