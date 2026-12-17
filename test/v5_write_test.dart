import 'dart:io';

import 'package:auto_route/auto_route.dart';
import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_dialog.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_toast.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/route_entrance.dart';
import 'package:ziggle/app/modules/core/data/repositories/mock_analytics_repository.dart';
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
import 'package:ziggle/app/modules/notices/presentation/pages/notice_write_body_page.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/write/v5_compose_page.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/notice_body.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';
import 'package:ziggle/app/modules/user/domain/repositories/user_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/app/router.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/strings.g.dart';

class _Settings extends Fake implements HiveSettingRepository {
  @override
  bool useV5 = true;
}

class _Users extends Fake implements UserRepository {}

class _Repository extends Fake
    implements
        NoticeRepository,
        AiRepository,
        TagRepository,
        DraftSaveRepository {
  NoticeWriteDraftModel? saved;
  final requests = <String>[];
  DateTime? newDeadline;
  DateTime? modifiedDeadline;
  bool enforceServerDeadlinePresence = false;
  Object? translateError;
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
  Future<NoticeWriteDraftEntity?> getDraft() async => saved?.toEntity();
  @override
  Future<void> saveDraft(NoticeWriteDraftEntity draft) async {
    saved = NoticeWriteDraftModel.fromEntity(draft);
  }

  @override
  Future<void> deleteDraft() async => saved = null;

  @override
  Future<NoticeEntity> getNotice(
    int id, {
    bool isViewed = false,
    bool getAllLanguages = false,
    Language? lang,
  }) async => notice;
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
    return notice;
  }

  @override
  Future<NoticeEntity> modify({
    required int id,
    required String content,
    DateTime? deadline,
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
          builder: (data) => Text(
            'Detail ${data.argsAs<SingleNoticeShellRouteArgs>().notice?.id}',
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
    sl
      ..registerSingleton<AnalyticsRepository>(MockAnalyticsRepository())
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
            BlocProvider(create: (_) => UserBloc(_Users(), sl())),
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
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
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
}
