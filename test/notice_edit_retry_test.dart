import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/notices/data/models/author_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_content_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_model.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_write_draft_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_category.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/draft_save_repository.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_write_bloc.dart';
import 'package:ziggle/gen/strings.g.dart';

/// Keeps one notice the way ziggle-be does, so a test can look at what ended
/// up posted instead of at the calls that led there.
class _Server extends Fake implements NoticeRepository, DraftSaveRepository {
  _Server({bool bilingual = false})
    : notice = NoticeModel(
        id: 42,
        views: 0,
        langs: [Language.ko, if (bilingual) Language.en],
        createdAt: DateTime(2026),
        title: '제목',
        content: '<p>원문</p>',
        addedTitles: {
          Language.ko: '제목',
          if (bilingual) Language.en: 'Title',
        },
        addedContents: {
          Language.ko: '<p>원문</p>',
          if (bilingual) Language.en: '<p>Body</p>',
        },
        reactions: const [],
        author: const AuthorModel(name: '정보국', uuid: 'author'),
        category: NoticeCategory.recruit,
        deadline: DateTime(2030, 3),
        currentDeadline: DateTime(2030, 3),
        publishedAt: DateTime.now().add(const Duration(minutes: 10)),
      );

  NoticeModel notice;

  /// Requests that fail before reaching the server, by name.
  final failing = <String>{};

  /// Requests the server handles but whose response never arrives.
  final losingResponse = <String>{};
  bool editingClosed = false;

  Future<NoticeEntity> _handle(String name, NoticeModel Function() next) async {
    if (failing.contains(name)) throw StateError('$name failed');
    notice = next();
    if (losingResponse.contains(name)) throw StateError('$name timed out');
    return notice;
  }

  @override
  Future<NoticeEntity> getNotice(
    int id, {
    bool isViewed = false,
    bool getAllLanguages = false,
    Language? lang,
  }) => _handle('get', () => notice);

  @override
  Future<NoticeEntity> modify({
    required int id,
    required String content,
    DateTime? deadline,
    Language lang = Language.ko,
  }) => _handle('modify', () {
    if (editingClosed) {
      final request = RequestOptions();
      throw DioException.badResponse(
        statusCode: 403,
        requestOptions: request,
        response: Response<void>(statusCode: 403, requestOptions: request),
      );
    }
    return notice.copyWith(
      addedContents: {...notice.contents, lang: content},
      currentDeadline: deadline,
    );
  });

  @override
  Future<NoticeEntity> addAdditionalContent({
    required int id,
    required String content,
    DateTime? deadline,
  }) => _handle(
    'additional',
    () => notice.copyWith(
      currentDeadline: deadline ?? notice.currentDeadline,
      additionalContents: [
        ...notice.additionalContents,
        NoticeContentModel(
          id: notice.lastContentId + 1,
          lang: Language.ko,
          content: content,
          deadline: deadline,
          createdAt: DateTime(2026),
        ),
      ],
    ),
  );

  @override
  Future<NoticeEntity> writeForeign({
    required int id,
    String? title,
    required String content,
    required int contentId,
    required Language lang,
    DateTime? deadline,
  }) => _handle(contentId == 1 ? 'english' : 'additionalEnglish', () {
    if (contentId == 1) {
      expect(notice.langs, isNot(contains(lang)), reason: 'posted twice');
      return notice.copyWith(
        langs: [...notice.langs, lang],
        addedTitles: {...notice.titles, lang: title!},
        addedContents: {...notice.contents, lang: content},
      );
    }
    return notice.copyWith(
      additionalContents: [
        ...notice.additionalContents,
        NoticeContentModel(
          id: contentId,
          lang: lang,
          content: content,
          createdAt: DateTime(2026),
        ),
      ],
    );
  });

  Iterable<String> get additions =>
      notice.additionalContents.map((e) => '${e.id} ${e.lang.name} ${e.content}');
}

void main() {
  late NoticeWriteBloc bloc;

  void start(_Server server) {
    bloc = NoticeWriteBloc(server, server);
    addTearDown(bloc.close);
  }

  Future<void> publish(NoticeEntity original, NoticeWriteDraftEntity draft) {
    bloc
      ..add(NoticeWriteEvent.replaceDraft(draft))
      ..add(NoticeWriteEvent.publish(original));
    return pumpEventQueue();
  }

  bool failed() => bloc.state.mapOrNull(error: (_) => true) ?? false;
  NoticePublishIssue? issue() =>
      bloc.state.mapOrNull(done: (state) => state.issue);
  bool done() => bloc.state.mapOrNull(done: (_) => true) ?? false;

  NoticeWriteDraftEntity english(
    String body, {
    String title = 'Title',
    String? korean,
    String? additional,
  }) => NoticeWriteDraftEntity(
    titles: {Language.en: title},
    bodies: {Language.ko: ?korean, Language.en: body},
    additionalContent: {Language.ko: ?additional},
  );

  test('English edited after a partial failure is what ends up posted', () async {
    final server = _Server()..failing.add('additional');
    final original = server.notice;
    start(server);
    await publish(original, english('<p>First</p>', additional: '추가'));
    expect(failed(), isTrue);
    expect(server.notice.contents[Language.en], '<p>First</p>');

    server.failing.clear();
    await publish(original, english('<p>Second</p>', additional: '추가'));
    expect(done(), isTrue);
    expect(issue(), isNull);
    expect(server.notice.contents[Language.en], '<p>Second</p>');
    expect(server.additions, ['2 ko 추가']);
  });

  test('a retry keeps a deadline changed by the first attempt', () async {
    final server = _Server(bilingual: true)..failing.add('additionalEnglish');
    final original = server.notice;
    final deadline = DateTime(2030, 5);
    NoticeWriteDraftEntity draft(String korean) => NoticeWriteDraftEntity(
      bodies: {Language.ko: korean},
      deadline: deadline,
      additionalContent: {Language.ko: '연장', Language.en: 'Extended'},
    );
    start(server);
    await publish(original, draft('<p>수정 1</p>'));
    expect(failed(), isTrue);

    server.failing.clear();
    await publish(original, draft('<p>수정 2</p>'));
    expect(done(), isTrue);
    expect(server.notice.contents[Language.ko], '<p>수정 2</p>');
    expect(server.notice.currentDeadline, deadline);
    expect(server.additions, ['2 ko 연장', '2 en Extended']);
  });

  for (final lost in ['english', 'additionalEnglish']) {
    test('nothing is posted twice when the $lost response is lost', () async {
      final bilingual = lost == 'additionalEnglish';
      final server = _Server(bilingual: bilingual)..losingResponse.add(lost);
      final original = server.notice;
      final draft = NoticeWriteDraftEntity(
        titles: {if (!bilingual) Language.en: 'Title'},
        bodies: {if (!bilingual) Language.en: '<p>English</p>'},
        additionalContent: {
          Language.ko: '추가',
          if (bilingual) Language.en: 'Update',
        },
      );
      start(server);
      await publish(original, draft);
      expect(failed(), isTrue);

      server.losingResponse.clear();
      await publish(original, draft);
      expect(done(), isTrue);
      expect(issue(), isNull);
      expect(server.additions, ['2 ko 추가', if (bilingual) '2 en Update']);
    });
  }

  test(
    'when the additional response is lost without a recorded id, retry fails as a conflict instead of adopting or reposting',
    () async {
      final server = _Server()..losingResponse.add('additional');
      final original = server.notice;
      const draft = NoticeWriteDraftEntity(
        additionalContent: {Language.ko: '추가'},
      );
      start(server);
      await publish(original, draft);
      expect(failed(), isTrue);
      expect(server.additions, ['2 ko 추가']);

      server.losingResponse.clear();
      await publish(original, draft);
      expect(failed(), isTrue);
      expect(done(), isFalse);
      expect(server.additions, ['2 ko 추가']);
    },
  );

  test(
    'changing Korean (and English) additional notice on retry blocks mismatched English and stays on edit with guidance',
    () async {
      await LocaleSettings.setLocale(AppLocale.ko);
      addTearDown(() => LocaleSettings.setLocale(AppLocale.en));
      final server = _Server(bilingual: true)..failing.add('additionalEnglish');
      final original = server.notice;
      NoticeWriteDraftEntity draft(String korean, String english) =>
          NoticeWriteDraftEntity(
            additionalContent: {Language.ko: korean, Language.en: english},
          );
      start(server);
      await publish(original, draft('월요일에 진행합니다', 'Monday'));
      expect(failed(), isTrue);
      expect(server.additions, ['2 ko 월요일에 진행합니다']);

      // Revising Korean and English after Korean was already posted must NOT
      // post mismatched English or create a second Korean addition.
      server.failing.clear();
      await publish(original, draft('화요일에 진행합니다', 'Tuesday'));
      expect(failed(), isTrue);
      expect(done(), isFalse);
      expect(
        bloc.state.mapOrNull(error: (s) => s.error),
        t.notice.write.result.additionalKoreanPosted,
      );
      expect(server.additions, ['2 ko 월요일에 진행합니다']);

      // Re-aligning Korean with the posted content allows posting the matching English.
      await publish(original, draft('월요일에 진행합니다', 'Monday'));
      expect(done(), isTrue);
      expect(issue(), isNull);
      expect(server.additions, ['2 ko 월요일에 진행합니다', '2 en Monday']);
    },
  );

  test('all four locales define notice.write.result.additionalKoreanPosted', () async {
    for (final locale in AppLocale.values) {
      expect(
        (await locale.build()).notice.write.result.additionalKoreanPosted,
        isNotEmpty,
      );
    }
  });

  test('the author is told when posted English can no longer change', () async {
    final server = _Server()..failing.add('additional');
    final original = server.notice;
    start(server);
    await publish(original, english('<p>First</p>', additional: '추가'));

    server
      ..failing.clear()
      ..editingClosed = true;
    await publish(original, english('<p>Second</p>', additional: '추가'));
    expect(issue(), NoticePublishIssue.postedKept);
    expect(server.notice.contents[Language.en], '<p>First</p>');
    expect(server.additions, ['2 ko 추가']);
  });

  test('the author is told when a posted English title differs', () async {
    final server = _Server()..failing.add('additional');
    final original = server.notice;
    start(server);
    await publish(original, english('<p>Body</p>', additional: '추가'));

    server.failing.clear();
    await publish(
      original,
      english('<p>Body</p>', title: 'New title', additional: '추가'),
    );
    expect(issue(), NoticePublishIssue.postedKept);
  });

  test('failing to reload the notice is not a failed publish', () async {
    final server = _Server()..failing.add('get');
    start(server);
    await publish(server.notice, english('<p>English</p>', korean: '<p>수정</p>'));
    expect(done(), isTrue);
    expect(issue(), NoticePublishIssue.refreshFailed);
    expect(server.notice.contents, {
      Language.ko: '<p>수정</p>',
      Language.en: '<p>English</p>',
    });
  });

  test('posting the same additional text again later is allowed', () async {
    final server = _Server();
    start(server);
    const draft = NoticeWriteDraftEntity(
      additionalContent: {Language.ko: '내일까지예요'},
    );
    await publish(server.notice, draft);
    await publish(server.notice, draft);
    expect(server.additions, ['2 ko 내일까지예요', '3 ko 내일까지예요']);
  });

  test(
    'a fresh Edit with matching Korean and English additional text posts a new id instead of reusing an existing unmatched Korean addition',
    () async {
      final server = _Server(bilingual: true)..failing.add('additionalEnglish');
      const draft = NoticeWriteDraftEntity(
        additionalContent: {Language.ko: '월요일에 진행합니다', Language.en: 'Monday'},
      );
      start(server);
      await publish(server.notice, draft);
      expect(failed(), isTrue);
      expect(server.additions, ['2 ko 월요일에 진행합니다']);

      // Reopening Edit starts a fresh attempt without a recorded id, so it
      // must always post a new additional-content id rather than matching text.
      server.failing.clear();
      start(server);
      await publish(server.notice, draft);
      expect(done(), isTrue);
      expect(issue(), isNull);
      expect(server.additions, [
        '2 ko 월요일에 진행합니다',
        '3 ko 월요일에 진행합니다',
        '3 en Monday',
      ]);
    },
  );

  test(
    'retry keeps the recorded additional-content id even if another session posts a newer addition',
    () async {
      final server = _Server(bilingual: true)..failing.add('additionalEnglish');
      final original = server.notice;
      const draft = NoticeWriteDraftEntity(
        additionalContent: {Language.ko: '내 공지', Language.en: 'My update'},
      );
      start(server);
      await publish(original, draft);
      expect(failed(), isTrue);
      expect(server.additions, ['2 ko 내 공지']);

      // Another session posts id=3 before this session retries.
      await server.addAdditionalContent(id: original.id, content: '다른 세션 공지');
      expect(server.additions, ['2 ko 내 공지', '3 ko 다른 세션 공지']);

      server.failing.clear();
      await publish(original, draft);
      expect(done(), isTrue);
      expect(issue(), isNull);
      expect(server.additions, [
        '2 ko 내 공지',
        '3 ko 다른 세션 공지',
        '2 en My update',
      ]);
    },
  );

  test(
    'retry does not adopt an unrecorded id > base.lastContentId created by another session',
    () async {
      final server = _Server(bilingual: true)..failing.add('additional');
      final original = server.notice;
      const draft = NoticeWriteDraftEntity(
        additionalContent: {Language.ko: '내 공지', Language.en: 'My update'},
      );
      start(server);
      await publish(original, draft);
      expect(failed(), isTrue);
      expect(server.additions, isEmpty);

      // Another session posts id=2 while this session never recorded an id.
      server.failing.clear();
      await server.addAdditionalContent(id: original.id, content: '다른 세션 공지');

      await publish(original, draft);
      expect(failed(), isTrue);
      expect(done(), isFalse);
      // Must NOT attach English to id=2 and must NOT repost.
      expect(server.additions, ['2 ko 다른 세션 공지']);
    },
  );
}
