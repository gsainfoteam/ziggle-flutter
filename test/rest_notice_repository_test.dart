import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/notices/data/data_sources/remote/document_api.dart';
import 'package:ziggle/app/modules/notices/data/data_sources/remote/image_api.dart';
import 'package:ziggle/app/modules/notices/data/data_sources/remote/notice_api.dart';
import 'package:ziggle/app/modules/notices/data/data_sources/remote/tag_api.dart';
import 'package:ziggle/app/modules/notices/data/data_sources/remote/ziggle_group_api.dart';
import 'package:ziggle/app/modules/notices/data/models/author_model.dart';
import 'package:ziggle/app/modules/notices/data/models/get_notice_query_model.dart';
import 'package:ziggle/app/modules/notices/data/models/modify_notice_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_model.dart';
import 'package:ziggle/app/modules/notices/data/repositories/rest_notice_repository.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_category.dart';
import 'package:ziggle/gen/strings.g.dart';

class _FakeNoticeApi extends Fake implements NoticeApi {
  final queries = <GetNoticeQueryModel>[];
  final completers = <Language, Completer<NoticeModel>>{};
  ModifyNoticeModel? lastModify;
  String? lastModifyLang;

  @override
  Future<NoticeModel> modifyNotice(
    int id,
    ModifyNoticeModel model,
    String? lang,
  ) async {
    lastModify = model;
    lastModifyLang = lang;
    return _notice(id, Language.ko);
  }

  @override
  Future<NoticeModel> getNotice(int id, GetNoticeQueryModel query) {
    queries.add(query);
    final pending = completers[query.lang];
    if (pending != null) return pending.future;
    return Future.value(_notice(id, query.lang));
  }

  static NoticeModel _notice(int id, Language lang) => NoticeModel(
    id: id,
    views: 10,
    langs: const [Language.ko, Language.en],
    createdAt: DateTime(2026, 3, 1),
    title: lang == Language.en ? 'English title' : '한국어 제목',
    content: lang == Language.en ? '<p>English body</p>' : '<p>한국어 본문</p>',
    reactions: const [],
    author: const AuthorModel(name: '정보국', uuid: 'u1'),
    category: NoticeCategory.recruit,
    publishedAt: DateTime(2026, 3, 1),
  );
}

class _FakeTagApi extends Fake implements TagApi {}

class _FakeImageApi extends Fake implements ImageApi {}

class _FakeDocumentApi extends Fake implements DocumentApi {}

class _FakeGroupApi extends Fake implements ZiggleGroupApi {}

void main() {
  late _FakeNoticeApi api;
  late RestNoticeRepository repo;

  setUp(() async {
    await LocaleSettings.setLocale(AppLocale.ko);
    api = _FakeNoticeApi();
    repo = RestNoticeRepository(
      api,
      _FakeTagApi(),
      _FakeImageApi(),
      _FakeDocumentApi(),
      _FakeGroupApi(),
    );
  });

  test('getNotice with explicit lang sends a single request keyed by that lang', () async {
    final result = await repo.getNotice(42, lang: Language.en);

    expect(api.queries.map((q) => q.lang).toList(), [Language.en]);
    expect(result.titles[Language.en], 'English title');
    expect(result.contents[Language.en], '<p>English body</p>');
  });

  test('getNotice with getAllLanguages fetches ko and en in parallel without duplicate ko', () async {
    final ko = Completer<NoticeModel>();
    final en = Completer<NoticeModel>();
    api.completers[Language.ko] = ko;
    api.completers[Language.en] = en;

    final future = repo.getNotice(42, getAllLanguages: true);
    // Allow microtasks to kick off parallel requests.
    await Future<void>.delayed(Duration.zero);

    // Both ko and en must be dispatched before either completes (1 RTT, 2 requests).
    expect(api.queries.map((q) => q.lang).toList(), [Language.ko, Language.en]);

    ko.complete(_FakeNoticeApi._notice(42, Language.ko));
    en.complete(_FakeNoticeApi._notice(42, Language.en));

    final result = await future;
    expect(api.queries, hasLength(2));
    expect(result.titles, {Language.ko: '한국어 제목', Language.en: 'English title'});
    expect(result.contents, {
      Language.ko: '<p>한국어 본문</p>',
      Language.en: '<p>English body</p>',
    });
  });

  test('ModifyNoticeModel omits deadline when null and preserves it when set', () async {
    final withoutDeadline = const ModifyNoticeModel(body: '<p>수정</p>').toJson();
    expect(withoutDeadline, {'body': '<p>수정</p>'});
    expect(withoutDeadline.containsKey('deadline'), isFalse);

    final due = DateTime(2030, 3, 1, 12, 34);
    final withDeadline = ModifyNoticeModel(
      body: '<p>수정</p>',
      deadline: due,
    ).toJson();
    expect(withDeadline, {
      'body': '<p>수정</p>',
      'deadline': due.toIso8601String(),
    });

    await repo.modify(id: 42, content: '<p>수정</p>');
    expect(api.lastModify!.toJson().containsKey('deadline'), isFalse);
    expect(api.lastModifyLang, isNull);

    await repo.modify(id: 42, content: '<p>Edit</p>', lang: Language.en);
    expect(api.lastModifyLang, 'en');
  });

  test('getNotice with getAllLanguages rethrows when a language in primary.langs fails', () async {
    final ko = Completer<NoticeModel>()
      ..complete(_FakeNoticeApi._notice(42, Language.ko));
    final en = Completer<NoticeModel>()
      ..completeError(StateError('en fetch failed'));
    api.completers[Language.ko] = ko;
    api.completers[Language.en] = en;

    await expectLater(
      repo.getNotice(42, getAllLanguages: true),
      throwsA(isA<StateError>()),
    );
  });

  test('getNotice with getAllLanguages ignores error for absent language not in primary.langs', () async {
    final koOnly = _FakeNoticeApi._notice(
      42,
      Language.ko,
    ).copyWith(langs: const [Language.ko]);
    api.completers[Language.ko] = Completer<NoticeModel>()..complete(koOnly);
    api.completers[Language.en] = Completer<NoticeModel>()
      ..completeError(StateError('not found'));

    final result = await repo.getNotice(42, getAllLanguages: true);
    expect(result.langs, [Language.ko]);
    expect(result.titles, {Language.ko: '한국어 제목'});
  });
}
