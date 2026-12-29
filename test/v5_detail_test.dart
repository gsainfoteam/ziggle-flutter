import 'dart:async';
import 'dart:typed_data';

import 'package:auto_route/auto_route.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_dialog.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_flame_icon.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_lottie.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_skeleton.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_toast.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/route_entrance.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_button.dart';
import 'package:ziggle/app/modules/core/data/repositories/mock_analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/data/models/author_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_content_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_document_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_model.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_list_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_category.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_copy_link_repository.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_share_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/cubit/copy_link_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/cubit/share_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/pages/detail_page.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_category_tag.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_detail_actions.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_detail_page.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/language_toggle.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/notice_body.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/notice_image_viewer.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/modules/user/domain/repositories/user_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/app/router.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/app/values/emojis.dart';
import 'package:ziggle/gen/strings.g.dart';

class _Settings extends Fake implements HiveSettingRepository {
  @override
  bool useV5 = true;
}

class _Users extends Fake implements UserRepository {}

class _User extends UserBloc {
  _User(String uuid) : super(_Users(), sl()) {
    emit(
      UserState.done(
        UserEntity(
          uuid: uuid,
          name: 'Kim',
          email: '',
          studentId: null,
          consent: DateTime(2026),
        ),
      ),
    );
  }
}

class _Notices extends Fake
    implements
        NoticeRepository,
        NoticeShareRepository,
        NoticeCopyLinkRepository {
  late NoticeEntity notice;
  final calls = <String>[];
  bool failBookmark = false;
  bool failReaction = false;
  Object? loadError;
  Completer<NoticeEntity>? pendingTranslate;

  @override
  Future<NoticeListEntity> getNotices({
    int? offset,
    int? limit,
    String? search,
    List<String> tags = const [],
    NoticeType type = NoticeType.all,
    String? groupId,
    String? authorId,
  }) async => NoticeListEntity(total: 1, list: [notice]);

  @override
  Future<NoticeListEntity> getBookmarks({int offset = 0}) async =>
      NoticeListEntity(
        total: notice.isBookmarked ? 1 : 0,
        list: [if (notice.isBookmarked) notice],
      );

  @override
  Future<void> setBookmark(int id, bool bookmarked) async {
    calls.add('bookmark $id $bookmarked');
    if (failBookmark) throw StateError('offline');
    notice = notice.copyWith(isBookmarked: bookmarked);
  }

  @override
  Future<NoticeEntity> getNotice(
    int id, {
    bool isViewed = false,
    bool getAllLanguages = false,
    Language? lang,
  }) async {
    if (lang != null) {
      calls.add('translate:${lang.name}');
      if (pendingTranslate != null) return pendingTranslate!.future;
      return (notice as NoticeModel).copyWith(
        addedTitles: {lang: 'English title'},
        addedContents: {lang: '<b>English</b>'},
      );
    }
    if (!getAllLanguages) {
      if (loadError != null) throw loadError!;
      return notice;
    }
    calls.add('translate');
    return (notice as NoticeModel).copyWith(
      addedTitles: {...notice.titles, Language.en: 'English title'},
      addedContents: {...notice.contents, Language.en: '<b>English</b>'},
    );
  }

  @override
  Future<void> deleteNotice(int id) async => calls.add('delete $id');

  @override
  Future<NoticeEntity> sendNotification(int id) async {
    calls.add('send $id');
    return notice = notice.copyWith(publishedAt: DateTime(2020));
  }

  @override
  Future<NoticeEntity> addReaction(int id, String emoji) async {
    calls.add('add $emoji');
    if (failReaction) throw StateError('offline');
    return notice = notice.addReaction(
      NoticeReaction.values.singleWhere((r) => r.emoji == emoji),
    );
  }

  @override
  Future<NoticeEntity> removeReaction(int id, String emoji) async {
    calls.add('remove $emoji');
    if (failReaction) throw StateError('offline');
    return notice = notice.removeReaction(
      NoticeReaction.values.singleWhere((r) => r.emoji == emoji),
    );
  }

  @override
  Future<bool> shareNotice(NoticeEntity notice) async {
    calls.add('share ${notice.id}');
    return true;
  }

  @override
  Future<bool> copyLink(NoticeEntity notice) async {
    calls.add('copy ${notice.id}');
    return true;
  }
}

class _Router extends RootStackRouter {
  @override
  List<AutoRoute> get routes {
    final detail = AppRouter().routes
        .singleWhere((r) => r.name == SingleNoticeShellRoute.name)
        .children!
        .singleWhere((r) => r.name == DetailRoute.name);
    return [
      AutoRoute(
        initial: true,
        page: PageInfo('Home', builder: (_) => const Text('Home')),
      ),
      AutoRoute(
        page: detail.page.copyWith(
          builder: (data) => RouteEntrance(
            // Keep the platform WebView deferred throughout the widget test.
            animation: const AlwaysStoppedAnimation(0.0),
            child: detail.page.builder(data),
          ),
        ),
      ),
    ];
  }
}

void main() {
  late _Notices repo;
  late _Settings settings;
  late NoticeModel notice;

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
    repo = _Notices();
    settings = _Settings();
    sl
      ..registerSingleton<AnalyticsRepository>(MockAnalyticsRepository())
      ..registerSingleton<HiveSettingRepository>(settings)
      ..registerSingleton<NoticeRepository>(repo);
    notice = NoticeModel(
      id: 42,
      views: 1,
      createdAt: DateTime.now(),
      title: '모집 안내',
      content: '<b>본문</b>',
      reactions: [],
      author: const AuthorModel(name: '인포팀', uuid: 'author'),
      category: NoticeCategory.recruit,
      publishedAt: DateTime.now().add(const Duration(minutes: 10)),
    );
  });
  tearDown(() => sl.reset());

  Future<void> open(WidgetTester tester, {bool author = false}) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    repo.notice = notice;
    final router = _Router();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: MultiBlocProvider(
          providers: [
            BlocProvider<UserBloc>(
              create: (_) => _User(author ? 'author' : 'reader'),
            ),
            BlocProvider(
              create: (_) => NoticeBloc(repo, sl(), initial: notice),
            ),
            BlocProvider(create: (_) => ShareCubit(repo)),
            BlocProvider(create: (_) => CopyLinkCubit(repo)),
          ],
          child: MaterialApp.router(
            routerConfig: router.config(
              navigatorObservers: () => [AutoRouteObserver()],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    router.push(const DetailRoute());
    // The classic page has a continuous animation. Wait for navigation only.
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('classic mode still opens the original detail page', (
    tester,
  ) async {
    settings.useV5 = false;
    await open(tester);
    expect(find.byType(DetailPage), findsOneWidget);
    expect(find.byType(V5DetailPage), findsNothing);
  });
  testWidgets('readers get the HTML body and no author actions', (
    tester,
  ) async {
    await open(tester);
    expect(find.byType(V5DetailPage), findsOneWidget);
    expect(
      tester.widget<NoticeBody>(find.byType(NoticeBody)).body,
      contains('<b>본문</b>'),
    );
    expect(find.text('수정 / 추가공지 작성'), findsNothing);
    expect(find.text('삭제'), findsNothing);
    expect(find.byType(LanguageToggle), findsNothing);
    expect(find.byType(BackdropFilter), findsNothing);
    await tap(tester, find.text('공지'));
    expect(find.text('Home'), findsOneWidget);
  });
  testWidgets('only a confirmed send publishes and hides the warning', (
    tester,
  ) async {
    await open(tester, author: true);
    final send = find.text('지금 바로 알림 보내기');
    final warning = find.text('알림을 보내면 수정이 불가능합니다.');
    expect(warning, findsOneWidget);
    await tap(tester, send);
    expect(find.text('지금 바로 알림을 보낼까요?'), findsOneWidget);
    for (final button in find.byType(V5Button).evaluate()) {
      expect(button.size, const Size(126, 52));
    }
    await tap(tester, find.text('취소'));
    expect(repo.calls, isEmpty);
    await tap(tester, send);
    await tap(tester, find.text('알림 보내기'));
    expect(repo.calls, ['send 42']);
    expect(send, findsNothing);
    expect(warning, findsNothing);
    expect(find.text('수정 / 추가공지 작성'), findsOneWidget);
    expect(find.text('삭제'), findsOneWidget);
  });
  testWidgets(
    'delete requires confirmation and returns to the previous route',
    (tester) async {
      await open(tester, author: true);
      await tap(tester, find.text('삭제'));
      expect(find.text('삭제한 공지는 되돌릴 수 없어요.'), findsOneWidget);
      await tap(tester, find.text('취소'));
      expect(repo.calls, isEmpty);
      await tap(tester, find.text('삭제'));
      await tap(
        tester,
        find.descendant(of: find.byType(V5Dialog), matching: find.text('삭제')),
      );
      expect(repo.calls, ['delete 42']);
      expect(find.text('Home'), findsOneWidget);
    },
  );
  testWidgets(
    'reactions toggle with the existing keys, share and copy use the same notice',
    (tester) async {
      await open(tester);
      final emojiChips = [
        for (final r in NoticeReaction.values)
          if (r != NoticeReaction.like)
            find.bySemanticsIdentifier('notice.detail.reaction.${r.name}'),
      ];
      final beforeRects = [for (final f in emojiChips) tester.getRect(f)];
      for (final reaction in [NoticeReaction.like, NoticeReaction.sad]) {
        final chip = find.bySemanticsIdentifier(
          'notice.detail.reaction.${reaction.name}',
        );
        await tap(tester, chip);
        expect(find.text('1'), findsOneWidget);
        // Toggling a reaction must not shift any emoji chip horizontally.
        for (var i = 0; i < emojiChips.length; i++) {
          expect(tester.getRect(emojiChips[i]), beforeRects[i]);
        }
        await tap(tester, chip);
        expect(find.text('1'), findsNothing);
      }
      await tap(tester, find.text('공유하기'));
      await tap(tester, find.text('링크 복사하기'));
      expect(repo.calls, [
        'add 🔥',
        'remove 🔥',
        'add 😧',
        'remove 😧',
        'share 42',
        'copy 42',
      ]);
      expect(find.text('복사가 완료되었습니다.'), findsOneWidget);
    },
  );
  testWidgets(
    'language switch updates the HTML and deduplicates additional notices',
    (tester) async {
      notice = notice.copyWith(
        langs: Language.values,
        deadline: DateTime(2024, 3, 10, 18),
        additionalContents: [
          for (final lang in Language.values)
            NoticeContentModel(
              id: 2,
              lang: lang,
              content: lang == Language.ko ? '연장' : 'Extended',
              deadline: DateTime(2024, 3, 30, 18),
              createdAt: DateTime(2024, 3, 8),
            ),
        ],
      );
      await open(tester);
      expect(find.text('연장'), findsOneWidget);
      expect(find.text('마감시각 변경'), findsOneWidget);
      expect(find.text('2024.03.10 18:00'), findsOneWidget);
      expect(find.text('2024.03.30 18:00'), findsOneWidget);
      await tap(tester, find.byType(LanguageToggle));
      expect(find.text('English title'), findsOneWidget);
      expect(
        tester.widget<NoticeBody>(find.byType(NoticeBody)).body,
        contains('<b>English</b>'),
      );
      expect(find.text('Extended'), findsOneWidget);
      expect(find.text('연장'), findsNothing);
      await tap(tester, find.byType(LanguageToggle));
      expect(find.text('모집 안내'), findsOneWidget);
      expect(repo.calls, ['translate:en']);
    },
  );
  testWidgets('the urgent deadline uses the feed chip until expiry', (
    tester,
  ) async {
    notice = notice.copyWith(
      currentDeadline: DateTime.now().add(const Duration(hours: 80)),
    );
    await open(tester);
    final chip = find.text('D - 3');
    expect(tester.widget<Text>(chip).style?.color, V5.orange500);
    expect(find.text('마감'), findsNothing);
    await tap(tester, find.text('공지'));
  });

  testWidgets('the small button keeps its height and invokes its action', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: V5Button(
            label: 'OK',
            size: V5ButtonSize.small,
            onPressed: () => taps++,
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(V5Button)).height, 34);
    await tap(tester, find.byType(V5Button));
    expect(taps, 1);
  });

  testWidgets('an expired deadline stays gray and pinned while scrolling', (
    tester,
  ) async {
    notice = notice.copyWith(
      currentDeadline: DateTime(2024, 3, 30, 18),
      tags: List.generate(80, (i) => '태그$i'),
    );
    await open(tester);
    final deadline = find.text('2024.03.30. 18:00');
    expect(find.text('마감'), findsOneWidget);
    expect(tester.widget<Text>(deadline).style?.color, V5.gray600);
    await tester.drag(find.byType(NestedScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(tester.getTopLeft(deadline).dy, inInclusiveRange(44, 100));
    expect(find.text('모집 안내').hitTestable(), findsNothing);
  });

  testWidgets('detail bookmark chip toggles state and syncs feed and bookmarks', (
    tester,
  ) async {
    repo.notice = notice;
    final feedCubit = V5FeedCubit(repo);
    addTearDown(feedCubit.close);
    await feedCubit.load(V5List.feed);
    await feedCubit.load(V5List.bookmarks);
    expect(feedCubit.state.feed.notices.single.isBookmarked, isFalse);
    expect(feedCubit.state.bookmarks.notices, isEmpty);

    await open(tester);
    final flame = find.byType(V5FlameIcon);
    expect(tester.getSize(flame), const Size(42, 42));

    final bookmark = find.bySemanticsIdentifier('notice.detail.bookmark');
    final share = find.bySemanticsIdentifier('notice.detail.share');
    final copy = find.bySemanticsIdentifier('notice.detail.copy');
    expect(tester.getSize(bookmark).height, tester.getSize(share).height);
    expect(tester.getCenter(share).dx, closeTo(tester.getCenter(flame).dx, 0.5));
    expect(
      tester.getCenter(share).dx - tester.getCenter(bookmark).dx,
      closeTo(tester.getCenter(copy).dx - tester.getCenter(share).dx, 0.5),
    );
    expect(tester.widget<Semantics>(bookmark).properties.selected, isFalse);

    await tap(tester, bookmark);
    expect(repo.calls, ['bookmark 42 true']);
    expect(tester.widget<Semantics>(bookmark).properties.selected, isTrue);
    expect(feedCubit.state.feed.notices.single.isBookmarked, isTrue);
    expect(feedCubit.state.bookmarks.notices.single.id, 42);

    await tap(tester, bookmark);
    expect(repo.calls, ['bookmark 42 true', 'bookmark 42 false']);
    expect(tester.widget<Semantics>(bookmark).properties.selected, isFalse);
    expect(feedCubit.state.feed.notices.single.isBookmarked, isFalse);
    expect(feedCubit.state.bookmarks.notices, isEmpty);

    repo.failBookmark = true;
    await tap(tester, bookmark);
    expect(find.byType(V5DetailPage), findsOneWidget);
    expect(find.text('변경 사항을 저장하지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
    expect(feedCubit.state.feed.notices.single.isBookmarked, isFalse);
  });

  testWidgets('detail footer report and block open v5 dialogs and pop', (
    tester,
  ) async {
    await open(tester);
    final icons = tester
        .widgetList<Icon>(find.byType(Icon))
        .map((icon) => icon.icon)
        .toList();
    expect(icons, [
      Emojis.crying,
      Emojis.surprised,
      Emojis.thinking,
      Emojis.anguished,
    ]);
    await tap(tester, find.text('공지 신고'));
    expect(find.byType(V5Dialog), findsOneWidget);
    await tap(tester, find.text('취소'));
    expect(find.byType(V5DetailPage), findsOneWidget);

    await tap(tester, find.text('공지 차단'));
    expect(find.byType(V5Dialog), findsOneWidget);
    await tap(
      tester,
      find.descendant(of: find.byType(V5Button), matching: find.text('공지 차단')),
    );
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets(
    'detail fire and emoji reactions sync globally with feed and bookmarks (and reverse)',
    (tester) async {
      notice = notice.copyWith(isBookmarked: true);
      repo.notice = notice;
      final feedCubit = V5FeedCubit(repo);
      addTearDown(feedCubit.close);
      await feedCubit.load(V5List.feed);
      await feedCubit.load(V5List.bookmarks);
      expect(feedCubit.state.feed.notices.single.likes, 0);
      expect(feedCubit.state.bookmarks.notices.single.likes, 0);

      await open(tester);
      final fireButton = find.bySemanticsIdentifier(
        'notice.detail.reaction.like',
      );
      expect(tester.widget<Semantics>(fireButton).properties.selected, isFalse);

      // Detail -> Feed & Bookmarks: add fire reaction.
      await tap(tester, fireButton);
      expect(tester.widget<Semantics>(fireButton).properties.selected, isTrue);
      expect(feedCubit.state.feed.notices.single.likes, 1);
      expect(
        feedCubit.state.feed.notices.single.reacted(NoticeReaction.like),
        isTrue,
      );
      expect(feedCubit.state.bookmarks.notices.single.likes, 1);
      expect(
        feedCubit.state.bookmarks.notices.single.reacted(NoticeReaction.like),
        isTrue,
      );

      // Detail -> Feed & Bookmarks: add another emoji reaction.
      final cryButton = find.bySemanticsIdentifier(
        'notice.detail.reaction.crying',
      );
      await tap(tester, cryButton);
      expect(
        feedCubit.state.feed.notices.single.reactionsBy(NoticeReaction.crying),
        1,
      );
      expect(
        feedCubit.state.bookmarks.notices.single.reactionsBy(
          NoticeReaction.crying,
        ),
        1,
      );

      // Feed -> Detail: toggling fire on feed updates the open detail screen too.
      await feedCubit.toggleLike(feedCubit.state.feed.notices.single);
      await tester.pumpAndSettle();
      expect(feedCubit.state.feed.notices.single.likes, 0);
      expect(feedCubit.state.bookmarks.notices.single.likes, 0);
      expect(tester.widget<Semantics>(fireButton).properties.selected, isFalse);

      // Failed reaction rolls back optimistic update on feed and bookmarks.
      repo.failReaction = true;
      await tap(tester, fireButton);
      expect(feedCubit.state.feed.notices.single.likes, 0);
      expect(
        feedCubit.state.feed.notices.single.reacted(NoticeReaction.like),
        isFalse,
      );
      expect(feedCubit.state.bookmarks.notices.single.likes, 0);
    },
  );

  testWidgets(
    'switching to English shows V5LoadingIndicator on LanguageToggle and skeleton over body while loading',
    (tester) async {
      final completer = Completer<NoticeEntity>();
      repo.pendingTranslate = completer;
      notice = notice.copyWith(langs: [Language.ko, Language.en]);
      await open(tester);

      // Tap toggle -> starts a single lang=en fetch and shows loading indicators.
      await tester.tap(find.byType(LanguageToggle));
      await tester.pump();
      expect(repo.calls, ['translate:en']);
      expect(
        find.descendant(
          of: find.byType(LanguageToggle),
          matching: find.byType(V5LoadingIndicator),
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (widget) => widget is V5DetailBodySkeleton && widget.animate,
        ),
        findsOneWidget,
      );

      // Tapping again while loading does not fire another request.
      await tester.tap(find.byType(LanguageToggle));
      await tester.pump();
      expect(repo.calls, ['translate:en']);

      // Completing the request hides loading indicators and shows English content.
      completer.complete(
        notice.copyWith(
          addedTitles: {Language.en: 'English title'},
          addedContents: {Language.en: '<p>English body</p>'},
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(LanguageToggle),
          matching: find.byType(V5LoadingIndicator),
        ),
        findsNothing,
      );
      expect(find.text('English title'), findsOneWidget);
    },
  );

  testWidgets(
    'V5DetailContent hides attachments when crawledUrl and documents are absent, and opens original link, file docs, and image docs appropriately',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final launched = <String>[];
      Future<void> pumpDetail(
        NoticeModel item, {
        double textScale = 1.0,
        Size size = const Size(393, 852),
      }) async {
        await tester.binding.setSurfaceSize(size);
        repo.notice = item;
        await tester.pumpWidget(
          TranslationProvider(
            child: MultiBlocProvider(
              providers: [
                BlocProvider<UserBloc>(create: (_) => _User('reader')),
                BlocProvider(
                  create: (_) => NoticeBloc(repo, sl(), initial: item),
                ),
                BlocProvider(create: (_) => ShareCubit(repo)),
                BlocProvider(create: (_) => CopyLinkCubit(repo)),
              ],
              child: MaterialApp(
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(textScale)),
                  child: child!,
                ),
                home: RouteEntrance(
                  animation: const AlwaysStoppedAnimation(0.0),
                  child: V5DetailContent(
                    notice: item,
                    onLaunchUrl: (url) async {
                      launched.add(url);
                      return true;
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
      }

      // 1) Without crawledUrl and documents: attachments block is hidden.
      await pumpDetail(notice);
      expect(find.text('원문 보기'), findsNothing);
      expect(find.bySemanticsIdentifier('notice.detail.crawledUrl'), findsNothing);

      // 2) With crawledUrl + non-image PDF + image PNG: renders below body & above actions.
      final withAttachments = notice.copyWith(
        crawledUrl: 'https://www.gist.ac.kr/kr/html/sub05/050209.html',
        documents: const [
          NoticeDocumentModel(
            url: 'https://files.example.com/guide.pdf',
            name: '모집안내서_최종본.pdf',
          ),
          NoticeDocumentModel(
            url: 'https://files.example.com/poster.png',
            name: '행사포스터.png',
          ),
        ],
      );
      await pumpDetail(withAttachments);

      final semantics = tester.ensureSemantics();
      try {
        expect(find.text('원문 보기'), findsOneWidget);
        expect(find.text('모집안내서_최종본.pdf'), findsOneWidget);
        expect(find.text('행사포스터.png'), findsOneWidget);

        // Placement: below NoticeBody and above V5DetailActions.
        expect(
          tester.getTopLeft(find.text('원문 보기')).dy,
          greaterThanOrEqualTo(tester.getTopLeft(find.byType(NoticeBody)).dy),
        );
        expect(
          tester.getBottomLeft(find.text('행사포스터.png')).dy,
          lessThanOrEqualTo(tester.getTopLeft(find.byType(V5DetailActions)).dy),
        );

        // Screen readers can read and activate every row.
        for (final (text, label) in [
          ('원문 보기', '원문 보기, 원본 링크'),
          ('모집안내서_최종본.pdf', '첨부파일: 모집안내서_최종본.pdf'),
          ('행사포스터.png', '첨부파일: 행사포스터.png'),
        ]) {
          expect(
            tester.getSemantics(find.text(text)),
            containsSemantics(label: label, isButton: true, hasTapAction: true),
          );
        }
      } finally {
        semantics.dispose();
      }

      // Tapping original link and PDF launches URL externally.
      await tester.tap(find.text('원문 보기'));
      await tester.pump();
      await tester.tap(find.text('모집안내서_최종본.pdf'));
      await tester.pump();
      expect(launched, [
        'https://www.gist.ac.kr/kr/html/sub05/050209.html',
        'https://files.example.com/guide.pdf',
      ]);

      // Tapping image document opens NoticeImageViewer instead of launching URL.
      await tester.tap(find.text('행사포스터.png'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(NoticeImageViewer), findsOneWidget);
      expect(launched, hasLength(2));

      // 3) Large font (2.0x) on narrow 320px screen wraps cleanly with zero overflow.
      await pumpDetail(
        withAttachments,
        textScale: 2.0,
        size: const Size(320, 568),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'detail reaction buttons and LanguageToggle expose localized Semantics labels and state',
    (tester) async {
      notice = notice.copyWith(langs: [Language.ko, Language.en]);
      await open(tester);
      final semantics = tester.ensureSemantics();
      try {
        for (final (reaction, label) in [
          ('like', '불 반응'),
          ('crying', '우는 반응'),
        ]) {
          final button = find.bySemanticsIdentifier(
            'notice.detail.reaction.$reaction',
          );
          expect(
            tester.getSemantics(button),
            containsSemantics(
              label: '$label 0',
              isButton: true,
              isSelected: false,
              hasTapAction: true,
            ),
          );
          tester.semantics.tap(find.semantics.byLabel('$label 0'));
          await tester.pumpAndSettle();
          expect(
            tester.getSemantics(button),
            containsSemantics(label: '$label 1', isSelected: true),
          );
        }

        final langNode = tester.getSemantics(find.byType(LanguageToggle));
        expect(langNode.label, contains('언어'));
        expect(langNode.value, contains('한국어'));
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'V5DetailActions report and block row wraps without overflow at 320px with 2.0x English text scale',
    (tester) async {
      await LocaleSettings.setLocale(AppLocale.en);
      addTearDown(() => LocaleSettings.setLocale(AppLocale.ko));
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      repo.notice = notice;
      await tester.pumpWidget(
        TranslationProvider(
          child: MultiBlocProvider(
            providers: [
              BlocProvider(create: (_) => NoticeBloc(repo, sl(), initial: notice)),
              BlocProvider(create: (_) => ShareCubit(repo)),
              BlocProvider(create: (_) => CopyLinkCubit(repo)),
            ],
            child: MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2.0)),
                child: child!,
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: V5DetailActions(notice: notice),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Report'), findsOneWidget);
      expect(find.textContaining('Block'), findsOneWidget);
    },
  );

  group('SingleNoticeShellLayout initial load failure (R10)', () {
    DioException httpError(int statusCode) => DioException(
      requestOptions: RequestOptions(path: '/notice/42'),
      response: Response<void>(
        requestOptions: RequestOptions(path: '/notice/42'),
        statusCode: statusCode,
      ),
    );

    RootStackRouter shellRouter({bool deepLinkOnly = false}) {
      final detail = AppRouter().routes
          .singleWhere((r) => r.name == SingleNoticeShellRoute.name)
          .children!
          .singleWhere((r) => r.name == DetailRoute.name);
      return RootStackRouter.build(
        routes: [
          if (!deepLinkOnly)
            AutoRoute(
              initial: true,
              page: PageInfo('Home', builder: (_) => const Text('Home')),
            ),
          AutoRoute(
            initial: deepLinkOnly,
            path: '/notice/:id',
            page: SingleNoticeShellRoute.page,
            children: [
              AutoRoute(
                path: '',
                page: detail.page.copyWith(
                  builder: (data) => RouteEntrance(
                    animation: const AlwaysStoppedAnimation(0.0),
                    child: detail.page.builder(data),
                  ),
                ),
              ),
            ],
          ),
          AutoRoute(
            path: '/feed',
            page: PageInfo(FeedRoute.name, builder: (_) => const Text('Feed')),
          ),
        ],
      );
    }

    Future<RootStackRouter> openShell(
      WidgetTester tester, {
      required bool useV5,
      NoticeEntity? preview,
      bool deepLinkOnly = false,
    }) async {
      settings.useV5 = useV5;
      repo.notice = notice;
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final router = shellRouter(deepLinkOnly: deepLinkOnly);
      addTearDown(router.dispose);
      await tester.pumpWidget(
        TranslationProvider(
          child: MultiBlocProvider(
            providers: [
              BlocProvider<UserBloc>(create: (_) => _User('reader')),
              BlocProvider(create: (_) => ShareCubit(repo)),
              BlocProvider(create: (_) => CopyLinkCubit(repo)),
            ],
            child: MaterialApp.router(
              routerConfig: router.config(
                deepLinkBuilder: deepLinkOnly
                    ? (_) => DeepLink([SingleNoticeShellRoute(id: 42)])
                    : null,
                navigatorObservers: () => [AutoRouteObserver()],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (!deepLinkOnly) {
        unawaited(
          router.push(
            preview != null
                ? SingleNoticeShellRoute(notice: preview)
                : SingleNoticeShellRoute(id: 42),
          ),
        );
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }
      return router;
    }

    for (final useV5 in [true, false]) {
      final buttonType = useV5 ? V5Button : ZiggleButton;

      testWidgets(
        '404 deleted notice deep link shows not-found message and back button without infinite loader (v5=$useV5)',
        (tester) async {
          repo.loadError = httpError(404);
          await openShell(tester, useV5: useV5);

          expect(find.byType(V5LoadingIndicator), findsNothing);
          expect(find.text('삭제되었거나 찾을 수 없는 공지예요.'), findsOneWidget);
          expect(find.text('다시 시도'), findsNothing);
          expect(
            find.widgetWithText(buttonType, '돌아가기'),
            findsOneWidget,
          );

          await tester.tap(find.widgetWithText(buttonType, '돌아가기'));
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(find.text('Home'), findsOneWidget);
        },
      );

      testWidgets(
        'transient initial load failure shows error, retry, and back; retrying loads detail (v5=$useV5)',
        (tester) async {
          repo.loadError = httpError(500);
          await openShell(tester, useV5: useV5, preview: notice);

          expect(find.byType(V5LoadingIndicator), findsNothing);
          expect(find.text('공지를 불러오지 못했어요.'), findsOneWidget);
          expect(find.text('다시 시도'), findsOneWidget);
          expect(find.text('돌아가기'), findsOneWidget);

          repo.loadError = null;
          await tester.tap(find.widgetWithText(buttonType, '다시 시도'));
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(
            find.byType(useV5 ? V5DetailPage : DetailPage),
            findsOneWidget,
          );
        },
      );
    }

    testWidgets(
      '403 forbidden notice shows permission message and cold deep link back goes to FeedRoute',
      (tester) async {
        repo.loadError = httpError(403);
        await openShell(tester, useV5: true, deepLinkOnly: true);

        expect(find.byType(V5LoadingIndicator), findsNothing);
        expect(find.text('이 공지를 볼 수 있는 권한이 없어요.'), findsOneWidget);
        expect(find.text('다시 시도'), findsNothing);

        await tester.tap(find.text('돌아가기'));
        await tester.pumpAndSettle();
        expect(find.text('Feed'), findsOneWidget);
      },
    );

    test('all four locales define notice.detail.loadError strings', () async {
      for (final locale in AppLocale.values) {
        final copy = (await locale.build()).notice.detail.loadError;
        expect(copy.notFound, isNotEmpty);
        expect(copy.forbidden, isNotEmpty);
        expect(copy.failed, isNotEmpty);
        expect(copy.goBack, isNotEmpty);
      }
    });
  });

  group('V5DetailContent attachment link failure handling (R11)', () {
    testWidgets(
      'handles false return, thrown exception, and unsupported schemes with a v5 error toast',
      (tester) async {
        addTearDown(V5Toast.dismiss);
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final attempted = <String>[];
        Future<bool> Function(String) launcher = (url) async {
          attempted.add(url);
          return false;
        };

        final item = notice.copyWith(
          crawledUrl: 'https://www.gist.ac.kr/original',
          documents: const [
            NoticeDocumentModel(
              url: 'https://files.example.com/throws.pdf',
              name: '예외문서.pdf',
            ),
            NoticeDocumentModel(
              url: 'javascript:alert(1)',
              name: '잘못된스킴.pdf',
            ),
          ],
        );
        repo.notice = item;

        await tester.pumpWidget(
          TranslationProvider(
            child: MultiBlocProvider(
              providers: [
                BlocProvider<UserBloc>(create: (_) => _User('reader')),
                BlocProvider(
                  create: (_) => NoticeBloc(repo, sl(), initial: item),
                ),
                BlocProvider(create: (_) => ShareCubit(repo)),
                BlocProvider(create: (_) => CopyLinkCubit(repo)),
              ],
              child: MaterialApp(
                home: RouteEntrance(
                  animation: const AlwaysStoppedAnimation(0.0),
                  child: V5DetailContent(
                    notice: item,
                    onLaunchUrl: (url) => launcher(url),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        // 1) Returning false shows v5 error toast.
        await tester.tap(find.text('원문 보기'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(attempted, ['https://www.gist.ac.kr/original']);
        expect(find.text('링크를 열 수 없어요.'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));

        // 2) Throwing exception is caught and shows v5 error toast.
        launcher = (url) async {
          attempted.add(url);
          throw StateError('launcher crashed');
        };
        await tester.tap(find.text('예외문서.pdf'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(attempted.last, 'https://files.example.com/throws.pdf');
        expect(find.text('링크를 열 수 없어요.'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 3));

        // 3) Unsupported scheme is blocked without calling launcher and shows toast.
        final callsBefore = attempted.length;
        await tester.tap(find.text('잘못된스킴.pdf'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(attempted.length, callsBefore);
        expect(find.text('링크를 열 수 없어요.'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
      },
    );

    test('all four locales define v5.linkOpenFailed', () async {
      for (final locale in AppLocale.values) {
        expect((await locale.build()).v5.linkOpenFailed, isNotEmpty);
      }
    });
  });

  group('V5DetailContent AI summary', () {
    // 1x1 transparent PNG bytes for offline photo rendering.
    final transparentPng = Uint8List.fromList(const [
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
      0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
      0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
      0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
      0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
      0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
    ]);

    NoticeEntity buildNotice({
      String? summary,
      List<ImageProvider> images = const [],
      List<Language> langs = const [Language.ko],
    }) => NoticeEntity(
      id: 42,
      views: 1,
      langs: langs,
      deadline: null,
      currentDeadline: null,
      createdAt: DateTime(2026, 3, 10, 14, 20),
      deletedAt: null,
      tags: const ['수강신청'],
      titles: const {Language.ko: '공지 제목'},
      contents: const {Language.ko: '<p>본문 내용</p>'},
      additionalContents: const [],
      reactions: const [],
      author: const AuthorModel(name: '인포팀', uuid: 'author'),
      images: images,
      documents: const [],
      isReminded: false,
      isBookmarked: false,
      publishedAt: DateTime(2026, 3, 10, 14, 20),
      group: null,
      category: NoticeCategory.academic,
      crawledUrl: null,
      summary: summary,
    );

    Future<void> pumpDetail(
      WidgetTester tester,
      NoticeEntity item, {
      bool preview = false,
      Size size = const Size(393, 852),
      double textScale = 1.0,
      Key? key,
    }) async {
      await tester.binding.setSurfaceSize(size);
      repo.notice = item;
      final bloc = NoticeBloc(repo, sl(), initial: item);
      addTearDown(() => unawaited(bloc.close()));
      await tester.pumpWidget(
        KeyedSubtree(
          key: key,
          child: TranslationProvider(
            child: MultiBlocProvider(
              providers: [
                BlocProvider<UserBloc>(create: (_) => _User('reader')),
                BlocProvider<NoticeBloc>.value(value: bloc),
                BlocProvider(create: (_) => ShareCubit(repo)),
                BlocProvider(create: (_) => CopyLinkCubit(repo)),
              ],
              child: MaterialApp(
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(textScale)),
                  child: child!,
                ),
                home: Scaffold(
                  body: RouteEntrance(
                    animation: const AlwaysStoppedAnimation(0.0),
                    child: V5DetailContent(
                      notice: item,
                      preview: preview,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets(
      'shows styled AI summary below tags/toggle and above photos, and above body when there are no photos',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));

        // 1) With photos and bilingual toggle: tags -> toggle -> summary -> photo.
        final withPhoto = buildNotice(
          summary: '  수강신청 정정 기간 안내 요약입니다.  ',
          images: [MemoryImage(transparentPng)],
          langs: const [Language.ko, Language.en],
        );
        await pumpDetail(tester, withPhoto, key: const ValueKey('with-photo'));

        final headerFinder = find.text('AI 요약');
        final bodySummaryFinder = find.text('수강신청 정정 기간 안내 요약입니다.');
        expect(headerFinder, findsOneWidget);
        expect(bodySummaryFinder, findsOneWidget);

        // Verify card styling tokens (gray50 bg, gray200 border, r10, padding 16x14).
        final summaryBox = tester.widget<DecoratedBox>(
          find.ancestor(
            of: headerFinder,
            matching: find.byType(DecoratedBox),
          ).first,
        );
        final decoration = summaryBox.decoration as BoxDecoration;
        expect(decoration.color, V5.gray50);
        expect(decoration.border, Border.all(color: V5.gray200));
        expect(decoration.borderRadius, BorderRadius.circular(10));

        final summaryPadding = tester.widget<Padding>(
          find.ancestor(
            of: headerFinder,
            matching: find.byType(Padding),
          ).first,
        );
        expect(
          summaryPadding.padding,
          const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        );

        final headerText = tester.widget<Text>(headerFinder);
        expect(headerText.style?.fontWeight, FontWeight.w700);
        expect(headerText.style?.fontSize, 14);
        expect(headerText.style?.color, V5.orange500);

        final summaryText = tester.widget<Text>(bodySummaryFinder);
        expect(summaryText.style?.fontSize, 15);
        expect(summaryText.style?.color, V5.gray900);
        expect(summaryText.maxLines, isNull);

        // Position: below tags & LanguageToggle, above photo.
        final tagBottom = tester.getBottomLeft(find.byType(V5CategoryTag)).dy;
        final toggleBottom = tester.getBottomLeft(find.byType(LanguageToggle)).dy;
        final summaryTop = tester.getTopLeft(find.byWidget(summaryBox)).dy;
        final summaryBottom = tester.getBottomLeft(find.byWidget(summaryBox)).dy;
        final photoTop = tester.getTopLeft(find.byType(Image).first).dy;
        expect(summaryTop, greaterThan(tagBottom));
        expect(summaryTop, greaterThan(toggleBottom));
        expect(summaryBottom, lessThan(photoTop));

        // 2) Without photos: tags -> summary -> NoticeBody.
        final withoutPhoto = buildNotice(summary: '사진 없는 공지 요약입니다.');
        await pumpDetail(
          tester,
          withoutPhoto,
          key: const ValueKey('without-photo'),
        );
        expect(find.text('AI 요약'), findsOneWidget);
        expect(find.text('사진 없는 공지 요약입니다.'), findsOneWidget);
        final tagBottomNoPhoto =
            tester.getBottomLeft(find.byType(V5CategoryTag)).dy;
        final summaryCardNoPhoto = find.ancestor(
          of: find.text('AI 요약'),
          matching: find.byType(DecoratedBox),
        ).first;
        final bodyTop = tester.getTopLeft(find.byType(NoticeBody)).dy;
        expect(
          tester.getTopLeft(summaryCardNoPhoto).dy,
          greaterThan(tagBottomNoPhoto),
        );
        expect(
          tester.getBottomLeft(summaryCardNoPhoto).dy,
          lessThan(bodyTop),
        );
      },
    );

    testWidgets(
      'hides AI summary without leaving extra gap when null, empty, whitespace-only, or in preview mode',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));

        // Baseline: null summary.
        await pumpDetail(
          tester,
          buildNotice(summary: null),
          key: const ValueKey('null-summary'),
        );
        expect(find.text('AI 요약'), findsNothing);
        final baselineBodyTop = tester.getTopLeft(find.byType(NoticeBody)).dy;

        // Empty string.
        await pumpDetail(
          tester,
          buildNotice(summary: ''),
          key: const ValueKey('empty-summary'),
        );
        expect(find.text('AI 요약'), findsNothing);
        expect(tester.getTopLeft(find.byType(NoticeBody)).dy, baselineBodyTop);

        // Whitespace-only.
        await pumpDetail(
          tester,
          buildNotice(summary: '   \n\t  '),
          key: const ValueKey('blank-summary'),
        );
        expect(find.text('AI 요약'), findsNothing);
        expect(tester.getTopLeft(find.byType(NoticeBody)).dy, baselineBodyTop);

        // Preview mode hides non-empty summary as well.
        await pumpDetail(
          tester,
          buildNotice(summary: '게시된 공지의 기존 요약'),
          preview: true,
          key: const ValueKey('preview-summary'),
        );
        expect(find.text('AI 요약'), findsNothing);
        expect(find.text('게시된 공지의 기존 요약'), findsNothing);
        expect(tester.getTopLeft(find.byType(NoticeBody)).dy, baselineBodyTop);
      },
    );

    testWidgets(
      'keeps Korean AI summary visible while loading and after switching to English',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final completer = Completer<NoticeEntity>();
        repo.pendingTranslate = completer;
        final item = buildNotice(
          summary: '한국어 AI 요약은 언어 전환 후에도 유지됩니다.',
          langs: const [Language.ko, Language.en],
        );
        await pumpDetail(tester, item, key: const ValueKey('lang-summary'));

        expect(find.text('AI 요약'), findsOneWidget);
        expect(find.text('한국어 AI 요약은 언어 전환 후에도 유지됩니다.'), findsOneWidget);

        // Switch to English -> still visible while loading.
        await tester.tap(find.byType(LanguageToggle));
        await tester.pump();
        expect(find.text('AI 요약'), findsOneWidget);
        expect(find.text('한국어 AI 요약은 언어 전환 후에도 유지됩니다.'), findsOneWidget);

        // Complete English response (even with null summary) -> summary stays visible.
        completer.complete(
          NoticeEntity(
            id: item.id,
            views: item.views,
            langs: item.langs,
            deadline: item.deadline,
            currentDeadline: item.currentDeadline,
            createdAt: item.createdAt,
            deletedAt: item.deletedAt,
            tags: item.tags,
            titles: const {Language.en: 'English title'},
            contents: const {Language.en: '<p>English body</p>'},
            additionalContents: const [],
            reactions: const [],
            author: item.author,
            images: const [],
            documents: const [],
            isReminded: false,
            isBookmarked: false,
            publishedAt: item.publishedAt,
            group: null,
            category: item.category,
            crawledUrl: null,
            summary: null,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('English title'), findsOneWidget);
        expect(find.text('AI 요약'), findsOneWidget);
        expect(find.text('한국어 AI 요약은 언어 전환 후에도 유지됩니다.'), findsOneWidget);
      },
    );

    testWidgets(
      'displays 500-character AI summary without overflow at 320px width and 2.0x text scale',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        addTearDown(
          () async => tester.runAsync(() => LocaleSettings.setLocale(AppLocale.ko)),
        );

        final longSummary = '가나다라마바사아자차' * 50; // 500 characters
        expect(longSummary.length, 500);

        for (final locale in [AppLocale.ko, AppLocale.ru]) {
          await tester.runAsync(() => LocaleSettings.setLocale(locale));
          await pumpDetail(
            tester,
            buildNotice(summary: longSummary),
            size: const Size(320, 568),
            textScale: 2.0,
            key: ValueKey('long-summary-${locale.languageCode}'),
          );
          expect(tester.takeException(), isNull);
          final text = tester.widget<Text>(find.text(longSummary));
          expect(text.maxLines, isNull);
        }
      },
    );
  });
}
