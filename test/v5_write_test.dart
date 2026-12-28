import 'dart:async';
import 'dart:io';

import 'package:auto_route/auto_route.dart';
import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_dialog.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_toast.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/route_entrance.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/data/repositories/mock_analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/enums/event_type.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/data/models/author_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_write_draft_model.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_group_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_write_draft_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/tag_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_category.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/ai_repository.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/draft_save_repository.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/tag_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/ai_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_write_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/tag_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/pages/notice_edit_page.dart';
import 'package:ziggle/app/modules/notices/presentation/pages/notice_write_body_page.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/write/v5_compose_page.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/write/v5_deadline_sheet.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/write/v5_editor.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/write/v5_options_page.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/notice_body.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/modules/user/domain/repositories/user_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/app/router.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/strings.g.dart';

class _RecordingAnalytics extends MockAnalyticsRepository {
  final logged = <(EventType, AnalyticsEvent)>[];

  @override
  void logEvent(EventType type, AnalyticsEvent event) {
    logged.add((type, event));
    super.logEvent(type, event);
  }
}

class _Settings extends Fake implements HiveSettingRepository {
  @override
  bool useV5 = true;
}

class _Users extends Fake implements UserRepository {
  @override
  Stream<UserEntity?> get me => Stream.value(
    UserEntity(
      uuid: 'u1',
      name: '작성자',
      email: 'author@gist.ac.kr',
      studentId: '20260001',
      consent: DateTime(2026),
    ),
  );
}

class _Repository extends Fake
    implements
        NoticeRepository,
        AiRepository,
        TagRepository,
        DraftSaveRepository {
  NoticeWriteDraftModel? saved;
  final savedByNotice = <int, NoticeWriteDraftModel>{};
  final requests = <String>[];
  DateTime? newDeadline;
  DateTime? modifiedDeadline;
  bool enforceServerDeadlinePresence = false;
  bool failWriteForeignOnce = false;
  Completer<void>? pendingWriteForeign;
  bool failSaveDraft = false;
  bool failSaveDraftOnce = false;
  bool failWrite = false;
  bool failGetNotice = false;
  Object? translateError;
  Completer<String>? pendingTranslate;
  NoticeModel notice = NoticeModel(
    id: 42,
    views: 0,
    createdAt: DateTime.now(),
    title: '모집 공지',
    content: '<p>원문</p>',
    reactions: [],
    author: const AuthorModel(name: '정보국', uuid: 'author'),
    category: NoticeCategory.recruit,
    currentDeadline: DateTime(2030, 3, 1, 12, 34, 30),
    deadline: DateTime(2030, 3, 1, 12, 34, 30),
    publishedAt: DateTime.now().add(const Duration(minutes: 10)),
  );

  @override
  Future<NoticeWriteDraftEntity?> getDraft({int? noticeId}) async =>
      (noticeId == null ? saved : savedByNotice[noticeId])?.toEntity();
  @override
  Future<void> saveDraft(NoticeWriteDraftEntity draft, {int? noticeId}) async {
    if (failSaveDraftOnce) {
      failSaveDraftOnce = false;
      throw StateError('transient disk error');
    }
    if (failSaveDraft) throw StateError('disk full');
    final model = NoticeWriteDraftModel.fromEntity(draft);
    if (noticeId == null) {
      saved = model;
    } else {
      savedByNotice[noticeId] = model;
    }
  }

  @override
  Future<void> deleteDraft({int? noticeId}) async {
    if (noticeId == null) {
      saved = null;
    } else {
      savedByNotice.remove(noticeId);
    }
  }

  @override
  Future<NoticeEntity> getNotice(
    int id, {
    bool isViewed = false,
    bool getAllLanguages = false,
    Language? lang,
  }) async {
    if (failGetNotice) throw StateError('offline');
    return notice;
  }
  @override
  Future<List<TagEntity>> searchTags(String search) async => [
    TagEntity(id: 1, name: '$search팀'),
  ];
  @override
  Future<String> translate({
    required String text,
    required Language targetLang,
  }) async {
    requests.add('translate ${targetLang.name} $text');
    final pending = pendingTranslate;
    if (pending != null) return pending.future;
    final error = translateError;
    if (error != null) throw error;
    return '<p>Translated body</p>';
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
    if (failWrite) throw StateError('write failed');
    requests.add('write ${type.name} $tags $title $content');
    return notice;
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
    requests.add('${lang.name} $id $title $content');
    if (pendingWriteForeign case final gate?) {
      await gate.future;
    }
    if (failWriteForeignOnce) {
      failWriteForeignOnce = false;
      throw StateError('foreign failed');
    }
    return notice;
  }

  @override
  Future<NoticeEntity> modify({
    required int id,
    required String content,
    DateTime? deadline,
    Language lang = Language.ko,
  }) async {
    modifiedDeadline = deadline;
    if (enforceServerDeadlinePresence) {
      notice = notice.copyWith(deadline: deadline, currentDeadline: deadline);
    }
    requests.add('modify $id $content');
    return notice;
  }

  @override
  Future<NoticeEntity> addAdditionalContent({
    required int id,
    required String content,
    DateTime? deadline,
  }) async {
    if (enforceServerDeadlinePresence &&
        (notice.currentDeadline != null) != (deadline != null)) {
      throw StateError("Can't add or remove deadline");
    }
    newDeadline = deadline;
    requests.add('additional $id $content');
    return notice;
  }
}

class _Router extends RootStackRouter {
  @override
  List<AutoRoute> get routes {
    final routes = AppRouter().routes;
    final detail = routes.singleWhere(
      (r) => r.name == SingleNoticeShellRoute.name,
    );
    final edit = detail.children!.singleWhere(
      (r) => r.name == NoticeEditShellRoute.name,
    );
    return [
      AutoRoute(
        initial: true,
        page: PageInfo('Home', builder: (_) => const Text('Home')),
      ),
      routes.singleWhere((r) => r.name == NoticeWriteShellRoute.name),
      AutoRoute(page: edit.page, children: edit.children),
      AutoRoute(
        page: PageInfo(
          SingleNoticeShellRoute.name,
          builder: (data) => Scaffold(
            body: Text(
              'Detail ${data.argsAs<SingleNoticeShellRouteArgs>().notice?.id}',
            ),
          ),
        ),
      ),
    ];
  }
}

void main() {
  late _Repository repo;
  late _Settings settings;
  late _Router router;
  late _RecordingAnalytics analytics;
  setUpAll(() async {
    await initializeDateFormatting();
    await LocaleSettings.setLocale(AppLocale.ko);
    LocaleSettings.setPluralResolver(
      locale: AppLocale.ko,
      cardinalResolver: (n, {few, many, one, other, two, zero}) =>
          other ?? '$n',
    );
  });
  setUp(() {
    repo = _Repository();
    settings = _Settings();
    router = _Router();
    analytics = _RecordingAnalytics();
    sl
      ..registerSingleton<AnalyticsRepository>(analytics)
      ..registerSingleton<HiveSettingRepository>(settings)
      ..registerFactory(() => NoticeWriteBloc(repo, repo))
      ..registerFactory(() => AiBloc(repo))
      ..registerFactory(() => TagBloc(repo));
  });
  tearDown(() async {
    V5Toast.dismiss();
    router.dispose();
    await sl.reset();
  });

  Future<void> open(WidgetTester tester, {bool edit = false}) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      TranslationProvider(
        child: MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) =>
                  UserBloc(_Users(), sl())..add(const UserEvent.init()),
            ),
            BlocProvider(
              create: (_) => NoticeBloc(repo, sl(), initial: repo.notice),
            ),
          ],
          child: MaterialApp.router(
            // Defer platform WebViews while exercising the preview routes.
            builder: (_, child) => RouteEntrance(
              animation: const AlwaysStoppedAnimation(0),
              child: child!,
            ),
            routerConfig: router.config(
              navigatorObservers: () => [AutoRouteObserver()],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    router.push(
      edit ? const NoticeEditShellRoute() : const NoticeWriteShellRoute(),
    );
    if (settings.useV5) {
      await tester.pumpAndSettle();
    } else {
      // The classic editor keeps scheduling frames while the cursor blinks.
      for (
        var i = 0;
        i < 10 && find.byType(NoticeWriteBodyPage).evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.pump();
    final finder = find.text(label).last;
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> checkAllConsents(WidgetTester tester) async {
    for (final title in [
      '알림은 공지 게시 15분 후에 발송됩니다.',
      '수정은 알림 발송 전에만 가능합니다.',
      '긴급한 공지의 경우 작성자 설정에서 즉시 알림을 발송하실 수 있습니다.',
    ]) {
      await tap(tester, title);
    }
  }

  Future<void> typeBody(WidgetTester tester, String text) async {
    final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
    editor.controller.replaceText(
      0,
      0,
      text,
      TextSelection.collapsed(offset: text.length),
    );
    await tester.pump();
  }

  const draft = NoticeWriteDraftModel(
    titles: {Language.ko: '제목'},
    bodies: {Language.ko: '<p>본문</p>'},
  );

  testWidgets('classic mode retains the original composer', (tester) async {
    settings.useV5 = false;
    await open(tester);
    expect(find.byType(NoticeWriteBodyPage), findsOneWidget);
    expect(find.byType(V5ComposePage), findsNothing);
  });

  testWidgets(
    'the empty editor requires a title and body, then saves both languages',
    (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), '제목');
      await tap(tester, '다음');
      expect(find.text('공지 작성'), findsOneWidget);
      await typeBody(tester, '본문');
      await tap(tester, 'English');
      await tap(tester, 'AI로 번역해서 시작하기');
      expect(repo.requests.single, contains('translate en <p>본문</p>'));
      await tester.enterText(find.byType(TextField), 'Title');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(V5Dialog), findsOneWidget);
      expect(find.byType(CupertinoAlertDialog), findsNothing);
      final popButtons = [
        find.text('임시 저장하고 나가기'),
        find.text('저장하지 않고 나가기'),
        find.text('계속 작성하기'),
      ].map((f) => tester.getRect(find.ancestor(of: f, matching: find.byType(V5Button)))).toList();
      expect(popButtons[0].height, 52);
      expect(popButtons[1].height, 52);
      expect(popButtons[2].height, 52);
      expect(popButtons[0].left, popButtons[1].left);
      expect(popButtons[1].left, popButtons[2].left);
      expect(popButtons[0].bottom, lessThan(popButtons[1].top));
      expect(popButtons[1].bottom, lessThan(popButtons[2].top));
      await tap(tester, '임시 저장하고 나가기');
      expect(repo.saved!.aiTranslated, isTrue);
      router.push(const NoticeWriteShellRoute());
      await tester.pumpAndSettle();
      await tap(tester, 'English');
      expect(find.text('Title'), findsOneWidget);
      expect(find.text('AI 번역 취소'), findsOneWidget);
      await tap(tester, 'AI 번역 취소');
      await tap(tester, '다음');
      await tap(tester, '모집');
      await tap(tester, '발행하기');
      await checkAllConsents(tester);
      await tap(tester, '발행하기');
      expect(repo.requests, hasLength(2));
      expect(repo.requests.last, contains('write recruit [] 제목 <p>본문</p>'));
      expect(repo.saved, isNull);
      expect(find.text('Detail 42'), findsOneWidget);
    },
  );

  testWidgets(
    'category, tag search, English and confirmation control the submitted notice',
    (tester) async {
      repo.saved = draft;
      await open(tester);
      await tap(tester, '다음');
      await tap(tester, '발행하기');
      expect(find.text('이대로 발행할까요?'), findsNothing);
      await tap(tester, '모집');
      await tap(tester, '태그 입력');
      await tester.enterText(find.byType(TextField), '인포');
      await tester.pumpAndSettle();
      await tap(tester, '인포팀');
      await tap(tester, '완료');
      expect(find.text('#인포팀'), findsOneWidget);
      await tap(tester, '영어 버전');
      await tap(tester, '직접 작성하기');
      await tester.enterText(find.byType(TextField), 'Title');
      await typeBody(tester, 'English body');
      await tap(tester, '다음');
      await tap(tester, '발행하기');
      expect(find.text('한국어 · English'), findsOneWidget);
      await tap(tester, '취소');
      expect(repo.requests, isEmpty);
      await tap(tester, '발행하기');
      await checkAllConsents(tester);
      await tap(tester, '발행하기');
      expect(repo.requests, [
        'write recruit [인포팀] 제목 <p>본문</p>',
        'en 42 Title <p>English body</p>',
      ]);
    },
  );

  testWidgets(
    'body edit, additional content and a one-minute deadline change coexist',
    (tester) async {
      await open(tester, edit: true);
      await tap(tester, '본문 수정');
      await typeBody(tester, '수정 ');
      await tap(tester, '완료');
      await tap(tester, '추가 공지 작성');
      await tester.enterText(find.byType(TextField), '연장합니다');
      await tap(tester, '완료');
      await tap(tester, '마감일');
      await tap(tester, '35');
      await tap(tester, '변경');
      await tap(tester, '발행');
      expect(repo.newDeadline, DateTime(2030, 3, 1, 12, 35));
      expect(repo.requests, ['modify 42 <p>수정 원문</p>', 'additional 42 연장합니다']);
      expect(find.text('Home'), findsOneWidget);
    },
  );

  testWidgets(
    'expired notices only accept missing English or additional content',
    (tester) async {
      repo.notice = repo.notice.copyWith(publishedAt: DateTime(2020));
      await open(tester, edit: true);
      await tap(tester, '본문 수정');
      expect(find.text('수정 가능한 시간이 지났어요'), findsOneWidget);
      await tap(tester, '영어 공지 작성');
      await tap(tester, '직접 작성하기');
      await tester.enterText(find.byType(TextField), 'Title');
      await typeBody(tester, 'English');
      await tap(tester, '완료');
      await tap(tester, '발행');
      expect(repo.requests, ['en 42 Title <p>English</p>']);
    },
  );

  testWidgets('bilingual notices require both additional messages', (
    tester,
  ) async {
    repo.notice = repo.notice.copyWith(
      langs: [Language.ko, Language.en],
      addedContents: {Language.ko: '원문', Language.en: 'Body'},
      addedTitles: {Language.ko: '제목', Language.en: 'Title'},
    );
    await open(tester, edit: true);
    expect(find.text('영어 공지 작성'), findsNothing);
    await tap(tester, '추가 공지 작성');
    await tester.enterText(find.byType(TextField), '추가');
    await tap(tester, '완료');
    await tap(tester, 'English');
    await tester.enterText(find.byType(TextField), 'Update');
    await tap(tester, '완료');
    await tap(tester, '발행');
    expect(repo.requests, ['additional 42 추가', 'en 42 null Update']);
  });

  testWidgets('a title-only draft can be reopened and completed', (
    tester,
  ) async {
    repo.saved = const NoticeWriteDraftModel(
      titles: {Language.ko: '제목'},
      bodies: {Language.ko: ''},
    );
    await open(tester);
    expect(find.text('제목'), findsOneWidget);
    await typeBody(tester, '본문');
    await tap(tester, '다음');
    expect(find.text('발행 옵션'), findsOneWidget);
  });

  testWidgets('a failed draft save keeps the editor open with an error', (
    tester,
  ) async {
    await open(tester);
    await typeBody(tester, '저장할 본문');
    repo.failSaveDraft = true;
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('임시 저장하고 나가기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('변경 사항을 저장하지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
    expect(find.byType(V5ComposePage), findsOneWidget);
    expect(
      find.textContaining('저장할 본문', findRichText: true),
      findsOneWidget,
    );

    repo.failSaveDraft = false;
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tap(tester, '임시 저장하고 나가기');
    expect(find.text('Home'), findsOneWidget);
    expect(repo.saved?.bodies[Language.ko], contains('저장할 본문'));
  });

  testWidgets('deadline-only changes preserve noon and midnight', (
    tester,
  ) async {
    await open(tester, edit: true);
    await tap(tester, '마감일');
    await tap(tester, 'AM');
    await tap(tester, '변경');
    await tap(tester, '발행');
    expect(repo.newDeadline, DateTime(2030, 3, 1, 0, 34));
    expect(repo.requests, ['additional 42 ']);
  });

  testWidgets('an edit that cannot be reloaded still counts as published', (
    tester,
  ) async {
    await open(tester, edit: true);
    await tap(tester, '추가 공지 작성');
    await tester.enterText(find.byType(TextField), '추가');
    await tap(tester, '완료');
    repo.failGetNotice = true;
    await tester.tap(find.text('발행'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(repo.requests, ['additional 42 추가']);
    expect(find.text('Home'), findsOneWidget);
    expect(
      find.widgetWithText(V5Toast, '수정한 내용은 게시됐어요. 공지를 다시 열면 확인할 수 있어요.'),
      findsOneWidget,
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
  });

  testWidgets('a failed load offers a retry instead of an incomplete editor', (
    tester,
  ) async {
    repo.failGetNotice = true;
    await open(tester, edit: true);
    expect(find.text('본문 수정'), findsNothing);
    expect(find.text('다시 시도'), findsOneWidget);

    repo.failGetNotice = false;
    await tap(tester, '다시 시도');
    expect(find.text('다시 시도'), findsNothing);
    await tap(tester, '본문 수정');
    expect(find.byType(V5ComposePage), findsOneWidget);
  });

  testWidgets(
    'the preview shows changes and closing its card keeps the preview open',
    (tester) async {
      await open(tester, edit: true);
      await tap(tester, '본문 수정');
      await typeBody(tester, '새 ');
      await tap(tester, '완료');
      await tap(tester, '미리보기');
      expect(
        tester.widget<NoticeBody>(find.byType(NoticeBody)).body,
        contains('새 원문'),
      );
      for (final action in [
        find.text('공유하기'),
        find.bySemanticsIdentifier('notice.detail.reaction.like'),
      ]) {
        await tester.ensureVisible(action);
        await tester.tapAt(tester.getCenter(action));
        await tester.pumpAndSettle();
      }
      await tap(tester, '피드 카드');
      expect(find.text('방금 전'), findsOneWidget);
      expect(find.text('새 원문'), findsOneWidget);
      await tap(tester, '닫기');
      expect(find.text('방금 전'), findsNothing);
      expect(find.text('피드 카드'), findsOneWidget);
      expect(repo.requests, isEmpty);
    },
  );

  testWidgets('shared photo note uses dry format and hides when empty', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, 'English');
    expect(find.textContaining('사진'), findsNothing);

    await router.maybePop();
    await tester.pumpAndSettle();

    repo.notice = repo.notice.copyWith(
      imageUrls: ['https://example.invalid/1.png', 'https://example.invalid/2.png', 'https://example.invalid/3.png'],
    );
    await open(tester, edit: true);
    await tap(tester, '영어 공지 작성');
    expect(find.text('사진 3장'), findsOneWidget);
    expect(find.textContaining('함께 보여요'), findsNothing);
  });

  test('shared photo note translations use dry format in all four locales', () async {
    expect(
      (await AppLocale.ko.build()).v5.compose.sharedPhotos(count: 3),
      '사진 3장',
    );
    expect(
      (await AppLocale.en.build()).v5.compose.sharedPhotos(count: 1),
      '1 photo',
    );
    expect(
      (await AppLocale.en.build()).v5.compose.sharedPhotos(count: 3),
      '3 photos',
    );
    expect(
      (await AppLocale.jp.build()).v5.compose.sharedPhotos(count: 3),
      '写真3枚',
    );
    expect(
      (await AppLocale.ru.build()).v5.compose.sharedPhotos(count: 3),
      '3 фото',
    );
  });

  testWidgets('formatting bar link button opens v5 link dialog', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.bySemanticsIdentifier('write.body'));
    await tester.pumpAndSettle();
    await typeBody(tester, 'Visit ');
    final barButtons = find.descendant(
      of: find.byType(SingleChildScrollView).last,
      matching: find.byType(GestureDetector),
    );
    // 5th button in the formatting bar is Link.
    await tester.tap(barButtons.at(4));
    await tester.pumpAndSettle();
    expect(find.byType(V5DialogFrame), findsOneWidget);
    expect(find.byType(CupertinoAlertDialog), findsNothing);
    final inputs = find.descendant(
      of: find.byType(V5DialogFrame),
      matching: find.byType(TextField),
    );
    await tester.enterText(inputs.at(0), 'Ziggle');
    await tester.enterText(inputs.at(1), 'https://ziggle.gistory.me');
    await tester.pumpAndSettle();
    await tap(tester, '추가');
    expect(find.byType(V5DialogFrame), findsNothing);
    final editor = tester.widget<QuillEditor>(find.byType(QuillEditor));
    expect(editor.controller.document.toPlainText(), contains('Ziggle'));
  });

  testWidgets(
    'translation failure shows friendly v5 error toast instead of DioException',
    (tester) async {
      final requestOptions = RequestOptions(path: '/ai/translate');
      repo.translateError = DioException.badResponse(
        statusCode: 404,
        requestOptions: requestOptions,
        response: Response<void>(
          statusCode: 404,
          requestOptions: requestOptions,
        ),
      );
      await open(tester);
      await typeBody(tester, '본문');
      await tap(tester, 'English');
      await tap(tester, 'AI로 번역해서 시작하기');

      expect(repo.requests.single, contains('translate en <p>본문</p>'));
      final toast = tester.widget<V5Toast>(find.byType(V5Toast));
      expect(toast.type, ToastType.error);
      expect(
        toast.message,
        '지금은 번역을 사용할 수 없어요. 잠시 후 다시 시도해 주세요.',
      );
      expect(find.textContaining('DioException'), findsNothing);

      // 401 errors remain suppressed by showToast.
      V5Toast.dismiss();
      await tester.pump();
      repo.translateError = DioException.badResponse(
        statusCode: 401,
        requestOptions: requestOptions,
        response: Response<void>(
          statusCode: 401,
          requestOptions: requestOptions,
        ),
      );
      await tap(tester, 'AI로 번역해서 시작하기');
      expect(find.byType(V5Toast), findsNothing);
    },
  );

  testWidgets(
    'edit English flow also shows friendly v5 error toast on translation failure',
    (tester) async {
      final requestOptions = RequestOptions(path: '/ai/translate');
      repo.translateError = DioException.badResponse(
        statusCode: 404,
        requestOptions: requestOptions,
        response: Response<void>(
          statusCode: 404,
          requestOptions: requestOptions,
        ),
      );
      await open(tester, edit: true);
      await tap(tester, '영어 공지 작성');
      await tap(tester, 'AI로 번역해서 시작하기');

      expect(repo.requests.single, contains('translate en <p>원문</p>'));
      final toast = tester.widget<V5Toast>(find.byType(V5Toast));
      expect(toast.type, ToastType.error);
      expect(
        toast.message,
        '지금은 번역을 사용할 수 없어요. 잠시 후 다시 시도해 주세요.',
      );
      expect(find.textContaining('DioException'), findsNothing);
    },
  );

  test('translateUnavailable translations are defined for all four locales', () async {
    expect(
      (await AppLocale.ko.build()).v5.compose.translateUnavailable,
      '지금은 번역을 사용할 수 없어요. 잠시 후 다시 시도해 주세요.',
    );
    expect(
      (await AppLocale.en.build()).v5.compose.translateUnavailable,
      'Translation is unavailable. Try again later.',
    );
    expect(
      (await AppLocale.jp.build()).v5.compose.translateUnavailable,
      '現在、翻訳を利用できません。後ほどお試しください。',
    );
    expect(
      (await AppLocale.ru.build()).v5.compose.translateUnavailable,
      'Перевод сейчас недоступен. Попробуйте позже.',
    );
  });

  testWidgets(
    'pre-publish body edit preserves existing deadline so follow-up additional notice does not 400',
    (tester) async {
      repo.enforceServerDeadlinePresence = true;
      final originalDeadline = repo.notice.deadline!;
      await open(tester, edit: true);
      await tap(tester, '본문 수정');
      await typeBody(tester, '수정 ');
      await tap(tester, '완료');
      await tap(tester, '추가 공지 작성');
      await tester.enterText(find.byType(TextField), '연장 안내');
      await tap(tester, '완료');
      await tap(tester, '발행');

      expect(repo.modifiedDeadline, originalDeadline);
      expect(repo.newDeadline, originalDeadline);
      expect(repo.requests, [
        'modify 42 <p>수정 원문</p>',
        'additional 42 연장 안내',
      ]);
      expect(find.text('Home'), findsOneWidget);
    },
  );

  testWidgets(
    'v5 publish confirm sheet requires all 3 consents, resets on reopen, logs analytics, and blocks unconsented paths',
    (tester) async {
      repo.saved = draft;
      await open(tester);
      await tap(tester, '다음');
      await tap(tester, '모집');

      // Visit preview and come back: must not publish without consent.
      await tap(tester, '미리보기');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(repo.requests, isEmpty);

      analytics.logged.clear();
      await tap(tester, '발행하기');
      expect(find.byType(V5PublishConfirmSheet), findsOneWidget);
      expect(
        analytics.logged.where(
          (e) => e.$1 == EventType.pageview && e.$2.name == 'write_config_publish',
        ),
        hasLength(1),
      );

      V5Button sheetPublishButton() => tester.widget<V5Button>(
        find.descendant(
          of: find.byType(V5PublishConfirmSheet),
          matching: find.widgetWithText(V5Button, '발행하기'),
        ),
      );

      // Initially disabled; tapping does not publish.
      expect(sheetPublishButton().onPressed, isNull);
      await tester.tap(
        find.descendant(
          of: find.byType(V5PublishConfirmSheet),
          matching: find.text('발행하기'),
        ),
      );
      await tester.pumpAndSettle();
      expect(repo.requests, isEmpty);

      // 1 checked -> still disabled.
      await tap(tester, '알림은 공지 게시 15분 후에 발송됩니다.');
      expect(sheetPublishButton().onPressed, isNull);

      // 2 checked -> still disabled.
      await tap(tester, '수정은 알림 발송 전에만 가능합니다.');
      expect(sheetPublishButton().onPressed, isNull);

      // Swipe down on the drag handle to dismiss -> no publish and checkboxes reset on reopen.
      await tester.dragFrom(
        tester.getRect(find.byType(V5PublishConfirmSheet)).topCenter +
            const Offset(0, 12),
        const Offset(0, 500),
      );
      await tester.pumpAndSettle();
      expect(find.byType(V5PublishConfirmSheet), findsNothing);
      expect(repo.requests, isEmpty);

      // Reopen -> all 3 reset to unchecked.
      await tap(tester, '발행하기');
      expect(sheetPublishButton().onPressed, isNull);

      // Check all 3 -> enabled.
      await checkAllConsents(tester);
      expect(sheetPublishButton().onPressed, isNotNull);

      // Uncheck 1 -> disabled again.
      await tap(tester, '수정은 알림 발송 전에만 가능합니다.');
      expect(sheetPublishButton().onPressed, isNull);
      expect(
        analytics.logged.any(
          (e) =>
              e.$1 == EventType.click &&
              e.$2.name == 'write_config_publish_agree' &&
              e.$2.parameters['value'] == 'off' &&
              e.$2.parameters['type'] == 'edit',
        ),
        isTrue,
      );

      // Re-check -> enabled, tap 발행하기 -> logs upload and publishes.
      await tap(tester, '수정은 알림 발송 전에만 가능합니다.');
      expect(sheetPublishButton().onPressed, isNotNull);
      await tap(tester, '발행하기');
      expect(
        analytics.logged.where(
          (e) =>
              e.$1 == EventType.click &&
              e.$2.name == 'write_config_publish_upload',
        ),
        hasLength(1),
      );
      expect(repo.requests, ['write recruit [] 제목 <p>본문</p>']);
    },
  );

  testWidgets(
    'v5 publish confirm sheet scrolls cleanly, keeps footer fixed, reveals full 3rd consent, and flashes scrollbar across 393x852, 360x640, 320x568, and 1.5x scale',
    (tester) async {
      final cases = [
        (const Size(393, 852), 1.0, const EdgeInsets.only(top: 59, bottom: 34)),
        (const Size(360, 640), 1.0, const EdgeInsets.only(top: 24, bottom: 16)),
        (const Size(320, 568), 1.0, EdgeInsets.zero),
        (const Size(320, 568), 1.5, EdgeInsets.zero),
      ];

      for (final (surface, textScale, viewPadding) in cases) {
        await tester.binding.setSurfaceSize(surface);
        await tester.pumpWidget(
          TranslationProvider(
            child: MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(textScale),
                  padding: viewPadding,
                  viewPadding: viewPadding,
                ),
                child: child!,
              ),
              home: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: TextButton(
                      onPressed: () => showModalBottomSheet<bool>(
                        context: context,
                        isScrollControlled: true,
                        useSafeArea: true,
                        backgroundColor: Colors.white,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(24),
                          ),
                        ),
                        builder: (_) => V5PublishConfirmSheet(
                          draft: NoticeWriteDraftEntity(
                            titles: const {Language.ko: '제목'},
                            bodies: const {Language.ko: '<p>본문</p>'},
                            type: NoticeType.recruit,
                            deadline: DateTime.now().add(
                              const Duration(days: 3),
                            ),
                            tags: const ['인포팀', '모집'],
                          ),
                        ),
                      ),
                      child: const Text('OPEN'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('OPEN'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(tester.takeException(), isNull);

        // Scrollbar flashes visible on open when scrollable.
        final scrollbar = tester.widget<RawScrollbar>(
          find.byType(RawScrollbar),
        );
        expect(scrollbar.thumbVisibility, isTrue);

        final publishBtnFinder = find.descendant(
          of: find.byType(V5PublishConfirmSheet),
          matching: find.widgetWithText(V5Button, '발행하기'),
        );
        final cancelBtnFinder = find.descendant(
          of: find.byType(V5PublishConfirmSheet),
          matching: find.widgetWithText(V5Button, '취소'),
        );
        final publishRectBefore = tester.getRect(publishBtnFinder);
        final cancelRectBefore = tester.getRect(cancelBtnFinder);
        expect(publishRectBefore.bottom, lessThanOrEqualTo(surface.height));
        expect(cancelRectBefore.bottom, lessThanOrEqualTo(surface.height));

        // Scroll all the way to the bottom.
        final scrollView = tester.widget<SingleChildScrollView>(
          find.descendant(
            of: find.byType(V5PublishConfirmSheet),
            matching: find.byType(SingleChildScrollView),
          ),
        );
        final controller = scrollView.controller!;
        expect(controller.position.maxScrollExtent, greaterThan(0));
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pumpAndSettle();

        // Wait past the 1.1s flash timer so no timer stays pending.
        await tester.pump(const Duration(milliseconds: 1200));

        // Footer buttons stay fixed in the exact same position.
        final publishRectAfter = tester.getRect(publishBtnFinder);
        final cancelRectAfter = tester.getRect(cancelBtnFinder);
        expect(publishRectAfter, publishRectBefore);
        expect(cancelRectAfter, cancelRectBefore);

        // Full 3rd consent item is unobstructed above the fixed footer bar (divider sits 12pt above buttons).
        final thirdConsentRect = tester.getRect(
          find.bySemanticsIdentifier('write.consent.urgent'),
        );
        final footerDividerTop = publishRectAfter.top - 12;
        expect(thirdConsentRect.bottom, lessThanOrEqualTo(footerDividerTop));
        if (textScale == 1.0) {
          expect(thirdConsentRect.top, greaterThanOrEqualTo(0));
        }

        await tester.tap(cancelBtnFinder);
        await tester.pumpAndSettle();
      }
      await tester.binding.setSurfaceSize(null);
    },
  );

  group('when only the English part of a new notice fails', () {
    const message = '한국어 공지는 게시됐어요. 영어 버전은 수정에서 다시 추가해 주세요.';
    const bilingual = NoticeWriteDraftModel(
      titles: {Language.ko: '한국어 제목', Language.en: 'English title'},
      bodies: {
        Language.ko: '<p>한국어 본문</p>',
        Language.en: '<p>English body</p>',
      },
      type: NoticeType.recruit,
    );
    const requests = [
      'write recruit [] 한국어 제목 <p>한국어 본문</p>',
      'en 42 English title <p>English body</p>',
    ];

    test(
      'publishing succeeds, keeps unsent English linked to the published notice, hides it from new compose, and restores it in Edit',
      () async {
        repo
          ..saved = bilingual
          ..failWriteForeignOnce = true;
        final bloc = NoticeWriteBloc(repo, repo)
          ..add(const NoticeWriteEvent.init())
          ..add(const NoticeWriteEvent.publish());
        await pumpEventQueue();
        addTearDown(bloc.close);

        expect(
          bloc.state.mapOrNull(done: (state) => state.issue),
          NoticePublishIssue.englishMissing,
        );
        expect(repo.requests, requests);
        // Saved draft keeps ONLY the unsent English linked to notice 42 (no Korean).
        // Normal compose draft is cleared; unsent English is stored under notice 42's key.
        expect(repo.saved, isNull);
        expect(repo.savedByNotice[42]?.publishedNoticeId, 42);
        expect(repo.savedByNotice[42]?.titles, {Language.en: 'English title'});
        expect(repo.savedByNotice[42]?.bodies, {
          Language.en: '<p>English body</p>',
        });

        // Reopening a new composer starts empty, and saving/publishing another
        // notice does not overwrite or delete notice 42's linked English draft.
        final reopened = NoticeWriteBloc(repo, repo)
          ..add(const NoticeWriteEvent.init());
        await pumpEventQueue();
        addTearDown(reopened.close);
        expect(reopened.state.draft.hasContents, isFalse);

        reopened.add(
          NoticeWriteEvent.replaceDraft(
            NoticeWriteDraftEntity(
              type: NoticeType.recruit,
              titles: const {Language.ko: '다른 공지'},
              bodies: const {Language.ko: '<p>다른 본문</p>'},
            ),
          ),
        );
        reopened.add(const NoticeWriteEvent.save());
        await pumpEventQueue();
        expect(repo.saved?.titles[Language.ko], '다른 공지');
        expect(repo.savedByNotice[42]?.titles[Language.en], 'English title');

        final prevNotice = repo.notice;
        repo.notice = prevNotice.copyWith(id: 99);
        reopened.add(const NoticeWriteEvent.publish());
        await pumpEventQueue();
        repo.notice = prevNotice;
        expect(repo.saved, isNull);
        expect(repo.savedByNotice[42]?.titles[Language.en], 'English title');

        // Opening Edit for another notice starts empty.
        final otherEdit = NoticeWriteBloc(repo, repo)
          ..add(const NoticeWriteEvent.init(noticeId: 99));
        await pumpEventQueue();
        addTearDown(otherEdit.close);
        expect(otherEdit.state.draft.hasContents, isFalse);

        // Opening Edit for notice 42 restores the unsent English draft and clears it after publish.
        final sameEdit = NoticeWriteBloc(repo, repo)
          ..add(const NoticeWriteEvent.init(noticeId: 42));
        await pumpEventQueue();
        addTearDown(sameEdit.close);
        expect(sameEdit.state.draft.titles, {Language.en: 'English title'});
        expect(sameEdit.state.draft.bodies, {Language.en: '<p>English body</p>'});

        sameEdit.add(NoticeWriteEvent.publish(repo.notice));
        await pumpEventQueue();
        expect(sameEdit.state.mapOrNull(done: (_) => true), isTrue);
        expect(repo.savedByNotice[42], isNull);
      },
    );

    test(
      'compose draft is cleared and linked English is saved BEFORE writeForeign starts',
      () async {
        final foreignGate = Completer<void>();
        repo
          ..saved = bilingual
          ..pendingWriteForeign = foreignGate;
        final bloc = NoticeWriteBloc(repo, repo)
          ..add(const NoticeWriteEvent.init())
          ..add(const NoticeWriteEvent.publish());
        await pumpEventQueue();
        addTearDown(bloc.close);

        // While writeForeign is still in flight (e.g. app killed mid-request):
        // Korean compose draft is already gone, and linked English is saved.
        expect(repo.requests.any((r) => r.startsWith('en 42 ')), isTrue);
        expect(repo.saved, isNull);
        expect(repo.savedByNotice[42]?.publishedNoticeId, 42);
        expect(repo.savedByNotice[42]?.titles, {Language.en: 'English title'});

        // Once writeForeign succeeds, the linked English draft is deleted too.
        foreignGate.complete();
        await pumpEventQueue();
        expect(bloc.state.mapOrNull(done: (_) => true), isTrue);
        expect(repo.savedByNotice[42], isNull);
      },
    );

    test(
      'compose draft is still deleted before writeForeign if saving linked English fails',
      () async {
        repo
          ..saved = bilingual
          ..failSaveDraft = true
          ..failWriteForeignOnce = true;
        final bloc = NoticeWriteBloc(repo, repo)
          ..add(const NoticeWriteEvent.init())
          ..add(const NoticeWriteEvent.publish());
        await pumpEventQueue();
        addTearDown(bloc.close);

        expect(bloc.state.mapOrNull(done: (s) => s.issue), NoticePublishIssue.englishMissing);
        expect(repo.saved, isNull);
        expect(repo.savedByNotice[42], isNull);
      },
    );

    test(
      'retries saving linked English after foreign write failure if pre-request save failed transiently',
      () async {
        repo
          ..saved = bilingual
          ..failSaveDraftOnce = true
          ..failWriteForeignOnce = true;
        final bloc = NoticeWriteBloc(repo, repo)
          ..add(const NoticeWriteEvent.init())
          ..add(const NoticeWriteEvent.publish());
        await pumpEventQueue();
        addTearDown(bloc.close);

        expect(
          bloc.state.mapOrNull(done: (s) => s.issue),
          NoticePublishIssue.englishMissing,
        );
        expect(repo.saved, isNull);
        expect(repo.savedByNotice[42]?.publishedNoticeId, 42);
        expect(repo.savedByNotice[42]?.titles, {Language.en: 'English title'});
      },
    );

    test('a failed Korean part keeps the draft and reports an error', () async {
      repo
        ..saved = bilingual
        ..failWrite = true;
      final bloc = NoticeWriteBloc(repo, repo)
        ..add(const NoticeWriteEvent.init())
        ..add(const NoticeWriteEvent.publish());
      await pumpEventQueue();
      addTearDown(bloc.close);

      expect(bloc.state.mapOrNull(error: (_) => true), isTrue);
      expect(repo.saved, bilingual);
    });

    testWidgets('v5 opens the notice with a toast', (tester) async {
      repo
        ..saved = bilingual
        ..failWriteForeignOnce = true;
      await open(tester);
      await tap(tester, '다음');
      await tap(tester, '발행하기');
      await checkAllConsents(tester);
      await tester.tap(find.text('발행하기').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Detail 42'), findsOneWidget);
      final toast = find.widgetWithText(V5Toast, message);
      expect(toast, findsOneWidget);
      expect(
        tester
            .renderObject<RenderParagraph>(
              find.descendant(of: toast, matching: find.byType(RichText)),
            )
            .didExceedMaxLines,
        isFalse,
      );
      expect(repo.requests, requests);
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });

    testWidgets('the classic UI opens the notice with a snack bar', (
      tester,
    ) async {
      settings.useV5 = false;
      repo
        ..saved = bilingual
        ..failWriteForeignOnce = true;
      await open(tester);
      const NoticeWriteConsentRoute().push(
        tester.element(find.byType(NoticeWriteBodyPage)),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      for (final id in [
        'consent.notification',
        'consent.edit',
        'consent.urgent',
        'consent.upload',
      ]) {
        final button = find.bySemanticsIdentifier('write.$id');
        await tester.ensureVisible(button);
        await tester.pump();
        await tester.tap(button);
        await tester.pump(const Duration(milliseconds: 100));
      }
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.text('Detail 42'), findsOneWidget);
      expect(find.widgetWithText(SnackBar, message), findsOneWidget);
      expect(repo.requests, requests);
    });
  });

  test('failed draft save emits error instead of saved', () async {
    final bloc = NoticeWriteBloc(repo, repo);
    addTearDown(bloc.close);
    bloc.add(
      NoticeWriteEvent.replaceDraft(
        NoticeWriteDraftEntity(
          titles: const {Language.ko: '임시 제목'},
          bodies: const {Language.ko: '<p>임시 본문</p>'},
        ),
      ),
    );
    await pumpEventQueue();

    repo.failSaveDraft = true;
    bloc.add(const NoticeWriteEvent.save());
    await pumpEventQueue();
    expect(bloc.state.mapOrNull(error: (_) => true), isTrue);
    expect(bloc.state.mapOrNull(saved: (_) => true), isNull);
  });

  testWidgets('V5FormatBar buttons expose localized Semantics labels and toggled state', (
    tester,
  ) async {
    final controller = QuillController.basic();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: Scaffold(body: V5FormatBar(controller: controller)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final semantics = tester.ensureSemantics();
    try {
      for (final label in [
        '제목 1',
        '제목 2',
        '굵게',
        '기울임꼴',
        '링크 삽입',
        '글머리 기호 목록',
        '밑줄',
        '키보드 숨기기',
      ]) {
        expect(
          tester.getSemantics(find.bySemanticsLabel(label)),
          containsSemantics(isButton: true, hasTapAction: true),
        );
      }
      final bold = find.bySemanticsLabel('굵게');
      expect(tester.getSemantics(bold), containsSemantics(isToggled: false));
      tester.semantics.tap(find.semantics.byLabel('굵게'));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(bold), containsSemantics(isToggled: true));
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('showV5DeadlineSheet defaults to a future timestamp when initial is null', (
    tester,
  ) async {
    DateTime? picked;
    final beforeOpen = DateTime.now();
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  picked = await showV5DeadlineSheet(context);
                },
                child: const Text('OPEN_DEADLINE'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('OPEN_DEADLINE'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(t.notice.write.link.change));
    await tester.pumpAndSettle();

    expect(picked, isNotNull);
    expect(picked!.isAfter(beforeOpen.add(const Duration(minutes: 30))), isTrue);
  });

  testWidgets(
    'expiry invalidates completed AI translation of unsaved Korean edits',
    (tester) async {
      repo.notice = repo.notice.copyWith(
        content: '<p>Monday</p>',
        publishedAt: DateTime.now().add(const Duration(seconds: 2)),
      );
      await open(tester, edit: true);
      await tap(tester, '본문 수정');

      await typeBody(tester, 'Tuesday');
      await tap(tester, 'English');
      await tap(tester, t.v5.compose.startAi);
      expect(find.text(t.v5.compose.aiDraft), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      expect(find.text(t.v5.compose.aiDraft), findsNothing);
      expect(find.text(t.v5.compose.startAi), findsOneWidget);
    },
  );

  testWidgets(
    'expiry rejects in-flight AI translation that used discarded Korean edits',
    (tester) async {
      final translateCompleter = Completer<String>();
      repo.pendingTranslate = translateCompleter;
      repo.notice = repo.notice.copyWith(
        content: '<p>Monday</p>',
        publishedAt: DateTime.now().add(const Duration(seconds: 2)),
      );
      await open(tester, edit: true);
      await tap(tester, '본문 수정');

      await typeBody(tester, 'Tuesday');
      await tap(tester, 'English');
      await tester.tap(find.text(t.v5.compose.startAi));
      await tester.pump();

      await tester.pump(const Duration(seconds: 3));
      translateCompleter.complete('<p>Stale Tuesday</p>');
      await tester.pumpAndSettle();

      expect(find.text(t.v5.compose.aiDraft), findsNothing);
      expect(find.text(t.v5.compose.startAi), findsOneWidget);
    },
  );

  testWidgets(
    'classic NoticeEditPage offers retry when full notice load fails',
    (tester) async {
      settings.useV5 = false;
      repo.failGetNotice = true;
      final noticeBloc = NoticeBloc(repo, sl(), initial: repo.notice);
      final writeBloc = NoticeWriteBloc(repo, repo);
      final editRouter = RootStackRouter.build(
        routes: [
          AutoRoute(
            initial: true,
            page: PageInfo('ClassicEdit', builder: (_) => const NoticeEditPage()),
          ),
        ],
      );
      addTearDown(noticeBloc.close);
      addTearDown(writeBloc.close);
      addTearDown(editRouter.dispose);

      await tester.pumpWidget(
        TranslationProvider(
          child: MultiBlocProvider(
            providers: [
              BlocProvider.value(value: noticeBloc),
              BlocProvider.value(value: writeBloc),
            ],
            child: MaterialApp.router(
              routerConfig: editRouter.config(
                navigatorObservers: () => [AutoRouteObserver()],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      noticeBloc.add(const NoticeEvent.getFull());
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));

      final retryFinder = find.text(t.v5.retry);
      expect(retryFinder, findsOneWidget);

      repo.failGetNotice = false;
      await tester.tap(retryFinder);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(retryFinder, findsNothing);
      expect(noticeBloc.state.isFull, isTrue);
    },
  );

  testWidgets(
    'removing an existing English draft in edit mode enables Done and persists the removal',
    (tester) async {
      for (final expired in [false, true]) {
        repo.notice = repo.notice.copyWith(
          publishedAt: expired
              ? DateTime.now().subtract(const Duration(minutes: 5))
              : DateTime.now().add(const Duration(minutes: 10)),
        );
        repo.savedByNotice[42] = const NoticeWriteDraftModel(
          publishedNoticeId: 42,
          titles: {Language.en: 'Draft EN title'},
          bodies: {Language.en: '<p>Draft EN body</p>'},
        );
        await open(tester, edit: true);
        await tap(tester, t.v5.compose.addEnglish);

        expect(find.text('Draft EN title'), findsOneWidget);
        await tap(tester, t.v5.compose.removeEnglish);

        // Done must remain enabled so the user can save removing the English draft.
        await tap(tester, t.common.done);
        // Stored linked English draft must also be cleared so reopening Edit
        // does not bring back the removed English.
        expect(repo.savedByNotice[42], isNull);
        // Back on V5EditPage; reopening Add English must show empty English state.
        await tap(tester, t.v5.compose.addEnglish);
        expect(find.text(t.v5.compose.startAi), findsOneWidget);
        expect(find.text('Draft EN title'), findsNothing);

        // Even after leaving and reopening the entire edit flow, English stays removed.
        await open(tester, edit: true);
        await tap(tester, t.v5.compose.addEnglish);
        expect(find.text(t.v5.compose.startAi), findsOneWidget);
        expect(find.text('Draft EN title'), findsNothing);
      }
    },
  );

  testWidgets(
    'discarding expired Korean edit in V5EditPage also discards AI English draft while keeping additional content',
    (tester) async {
      final publishedAt = DateTime.now().add(const Duration(seconds: 3));
      repo.notice = repo.notice.copyWith(
        content: '<p>Monday</p>',
        publishedAt: publishedAt,
      );
      await open(tester, edit: true);

      // Edit Korean body, generate AI English from it, and save to edit draft.
      await tap(tester, '본문 수정');
      await typeBody(tester, 'Tuesday');
      await tap(tester, 'English');
      await tap(tester, t.v5.compose.startAi);
      await tester.enterText(
        find.bySemanticsIdentifier('write.title'),
        'English Title',
      );
      await tester.pump();
      await tap(tester, t.common.done);

      // Also add an independent additional notice.
      await tap(tester, t.v5.compose.additional);
      await tester.enterText(find.byType(TextField), '별도 추가 공지');
      await tester.pump();
      await tap(tester, t.common.done);

      // Wait in real time until DateTime.now() passes publishedAt, then tap Publish.
      final remaining =
          publishedAt.difference(DateTime.now()) +
          const Duration(milliseconds: 50);
      if (remaining > Duration.zero) {
        await tester.runAsync(() => Future<void>.delayed(remaining));
      }
      await tester.pump();
      await tap(tester, t.notice.write.publish);

      // Expired dialog appears; Korean AND AI English are discarded, while
      // the independent additional notice remains and can still be published.
      expect(find.text(t.v5.compose.cannotEdit), findsOneWidget);
      await tap(tester, t.v5.compose.ok);

      await tap(tester, t.notice.write.publish);
      expect(repo.requests, contains('additional 42 별도 추가 공지'));
      expect(
        repo.requests.where((r) => r.startsWith('en 42 ')),
        isEmpty,
      );
    },
  );

  testWidgets(
    're-entering V5ComposePage after Korean edit expires drops AI English from discarded Korean edit but preserves linked recovered English',
    (tester) async {
      // Case 1: unlinked draft with Korean edit + AI English -> expires before re-entry.
      final publishedAt = DateTime.now().add(const Duration(seconds: 3));
      repo.notice = repo.notice.copyWith(
        content: '<p>Monday</p>',
        publishedAt: publishedAt,
      );
      await open(tester, edit: true);

      await tap(tester, '본문 수정');
      await typeBody(tester, 'Tuesday');
      await tap(tester, 'English');
      await tap(tester, t.v5.compose.startAi);
      await tester.enterText(
        find.bySemanticsIdentifier('write.title'),
        'Stale AI Title',
      );
      await tester.pump();
      await tap(tester, t.common.done);

      // Wait until the Korean edit window has expired, then re-enter Add English.
      final remaining =
          publishedAt.difference(DateTime.now()) +
          const Duration(milliseconds: 50);
      if (remaining > Duration.zero) {
        await tester.runAsync(() => Future<void>.delayed(remaining));
      }
      await tester.pump();
      await tap(tester, t.v5.compose.addEnglish);

      // Stale AI English from the discarded Korean edit is dropped on initState.
      expect(find.text(t.v5.compose.startAi), findsOneWidget);
      expect(find.text('Stale AI Title'), findsNothing);
      final writeBloc = tester
          .element(find.byType(V5ComposePage))
          .read<NoticeWriteBloc>();
      expect(writeBloc.state.draft.bodies, isEmpty);
      expect(writeBloc.state.draft.aiTranslated, isFalse);

      // Case 2: linked recovered English draft (publishedNoticeId) with aiTranslated=true
      // on an already-expired notice must NOT be dropped.
      repo.notice = repo.notice.copyWith(
        publishedAt: DateTime.now().subtract(const Duration(minutes: 5)),
      );
      repo.savedByNotice[42] = const NoticeWriteDraftModel(
        publishedNoticeId: 42,
        titles: {Language.en: 'Recovered AI Title'},
        bodies: {Language.en: '<p>Recovered AI Body</p>'},
        aiTranslated: true,
      );
      await open(tester, edit: true);
      await tap(tester, t.v5.compose.addEnglish);

      expect(find.text('Recovered AI Title'), findsOneWidget);
      expect(find.text(t.v5.compose.startAi), findsNothing);
    },
  );
}
