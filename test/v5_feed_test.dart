import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_flame_icon.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/data/repositories/mock_analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/enums/api_channel.dart';
import 'package:ziggle/app/modules/core/domain/enums/event_type.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/data/models/author_model.dart';
import 'package:ziggle/app/modules/notices/data/models/get_notices_query_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_model.dart';
import 'package:ziggle/app/modules/notices/data/models/translate_model.dart';
import 'package:ziggle/app/modules/notices/data/models/translation_result_model.dart';
import 'package:ziggle/app/modules/notices/domain/entities/author_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_list_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_category.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_list_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_bookmarks_page.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_deadline_chip.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_page.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_notice_card.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_notice_list.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_search_page.dart';
import 'package:ziggle/gen/strings.g.dart';

class _Repository extends Fake implements NoticeRepository {
  final calls = <(NoticeType, int?, String?)>[];
  final slow = Completer<NoticeListEntity>();
  NoticeEntity notice = NoticeEntity.mock(
    createdAt: DateTime.now(),
    title: '2024 seminar',
    content: 'Welcome',
  );
  bool fail = false;
  bool failList = false;
  bool waitForResponse = false;
  List<NoticeEntity>? saved;
  List<NoticeEntity>? feedItems;
  Future<NoticeListEntity>? nextBookmarks;
  Completer<void>? bookmarkGate;
  int? searchTotal;

  @override
  Future<NoticeListEntity> getNotices({
    int? offset,
    int? limit,
    String? search,
    List<String> tags = const [],
    NoticeType type = NoticeType.all,
    String? groupId,
    String? authorId,
  }) async {
    calls.add((type, offset, search));
    if (failList) throw StateError('offline');
    if (type == NoticeType.recruit || waitForResponse) return slow.future;
    if (feedItems != null && search == null) {
      final start = offset ?? 0;
      return NoticeListEntity(
        total: feedItems!.length,
        list: feedItems!.skip(start).take(1).toList(),
      );
    }
    final items = [
      if (search == null || notice.titles.current.contains(search)) notice,
    ];
    return NoticeListEntity(
      total: search == null ? items.length : searchTotal ?? items.length,
      list: items,
    );
  }

  @override
  Future<void> setBookmark(int id, bool bookmarked) async {
    await bookmarkGate?.future;
    if (fail) throw StateError('offline');
    notice = notice.copyWith(isBookmarked: bookmarked);
  }

  @override
  Future<NoticeListEntity> getBookmarks({int offset = 0}) async {
    final response = nextBookmarks;
    nextBookmarks = null;
    if (response != null) return response;
    final items = saved ?? [if (notice.isBookmarked) notice];
    return NoticeListEntity(
      total: items.length,
      list: items.skip(offset).take(1).toList(),
    );
  }

  @override
  Future<NoticeEntity> addReaction(int id, String emoji) async =>
      notice = notice.addReaction(NoticeReaction.like);

  @override
  Future<NoticeEntity> removeReaction(int id, String emoji) async =>
      notice = notice.removeReaction(NoticeReaction.like);
}

class _RecordingAnalytics extends MockAnalyticsRepository {
  final events = <(EventType, AnalyticsEvent)>[];

  @override
  void logEvent(EventType type, AnalyticsEvent event) =>
      events.add((type, event));
}

void main() {
  late _Repository repo;
  late V5FeedCubit cubit;
  setUp(() async {
    await LocaleSettings.setLocale(AppLocale.ko);
    repo = _Repository();
    cubit = V5FeedCubit(repo);
    sl.registerFactory<NoticeListBloc>(() => NoticeListBloc(repo));
  });
  tearDown(() async {
    await cubit.close();
    await sl.reset();
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  Widget app(Widget child) => TranslationProvider(
    child: MaterialApp(
      home: Scaffold(
        body: BlocProvider.value(value: cubit, child: child),
      ),
    ),
  );

  test('late category responses cannot overwrite the latest page', () async {
    final slow = cubit.select(NoticeType.recruit);
    await cubit.select(NoticeType.deadline);
    repo.slow.complete(NoticeListEntity(total: 0, list: []));
    await slow;
    expect(cubit.state.category, NoticeType.deadline);
    expect(cubit.state.feed.notices.single, repo.notice);
    await cubit.load(V5List.feed, more: true);
    expect(repo.calls, [
      (NoticeType.recruit, 0, null),
      (NoticeType.deadline, 0, null),
    ]);
  });

  test('a silent written refresh cannot strand a visible load', () async {
    repo.waitForResponse = true;
    final initial = cubit.load(V5List.written);
    expect(cubit.state.written.isLoading, isTrue);

    repo.waitForResponse = false;
    repo.failList = true;
    await cubit.load(V5List.written, silent: true);
    repo.slow.complete(NoticeListEntity(total: 1, list: [repo.notice]));
    await initial;

    expect(cubit.state.written.isLoading, isFalse);
    expect(cubit.state.written.mapOrNull(error: (_) => true), isTrue);

    repo.failList = false;
    await cubit.load(V5List.written);
    expect(cubit.state.written.notices, [repo.notice]);

    repo.failList = true;
    final cached = cubit.state.written;
    await cubit.load(V5List.written, silent: true);
    expect(cubit.state.written, cached);
  });

  test(
    'bookmark and reaction changes affect both tabs, failed writes do not',
    () async {
      await cubit.load(V5List.feed);
      await cubit.load(V5List.bookmarks);
      repo.fail = true;
      await expectLater(cubit.toggleBookmark(repo.notice), throwsStateError);
      expect(cubit.state.feed.notices.single.isBookmarked, isFalse);
      repo.fail = false;
      await cubit.toggleBookmark(repo.notice);
      expect(cubit.state.bookmarks.notices.single.isBookmarked, isTrue);
      await cubit.toggleLike(cubit.state.bookmarks.notices.single);
      expect(cubit.state.feed.notices.single.likes, 1);
      await cubit.toggleLike(cubit.state.feed.notices.single);
      expect(cubit.state.bookmarks.notices.single.likes, 0);
      await cubit.toggleBookmark(cubit.state.bookmarks.notices.single);
      expect(cubit.state.bookmarks.notices, isEmpty);
      expect(cubit.state.feed.notices.single.isBookmarked, isFalse);
    },
  );

  test('a late refresh preserves writes made on both tabs', () async {
    await cubit.load(V5List.feed);
    final snapshot = repo.notice;
    repo.waitForResponse = true;
    final refresh = cubit.load(V5List.feed);
    await cubit.toggleBookmark(snapshot);
    await cubit.load(V5List.bookmarks);
    await cubit.toggleLike(cubit.state.bookmarks.notices.single);
    repo.slow.complete(NoticeListEntity(total: 1, list: [snapshot]));
    await refresh;
    expect(cubit.state.feed.notices.single.isBookmarked, isTrue);
    expect(cubit.state.feed.notices.single.likes, 1);
  });

  test('a failed bookmarks reload keeps an unsaved notice removed', () async {
    final removed = repo.notice.copyWith(isBookmarked: true);
    final retained = NoticeEntity.fromId(2).copyWith(isBookmarked: true);
    final saved = NoticeListEntity(total: 2, list: [removed, retained]);
    repo.nextBookmarks = Future.value(saved);
    await cubit.load(V5List.bookmarks);
    final stale = Completer<NoticeListEntity>();
    repo.nextBookmarks = stale.future;
    final refresh = cubit.load(V5List.bookmarks);

    final replacement = Completer<NoticeListEntity>();
    repo.nextBookmarks = replacement.future;
    final unsave = cubit.toggleBookmark(removed);
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.bookmarks.notices, [retained]);
    replacement.completeError(StateError('offline'));
    await unsave;

    stale.complete(saved);
    await refresh;
    expect(cubit.state.bookmarks.mapOrNull(error: (_) => true), isTrue);
    expect(cubit.state.bookmarks.notices, [retained]);
    expect(cubit.state.bookmarks.total, 1);
  });

  test(
    'a bookmark saved after its list closes still reaches the other lists',
    () async {
      await cubit.load(V5List.feed);
      final written = V5FeedCubit(repo);
      final gate = repo.bookmarkGate = Completer<void>();
      final save = written.toggleBookmark(repo.notice);
      await written.close();

      gate.complete();
      await save;
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.feed.notices.single.isBookmarked, isTrue);
    },
  );

  test(
    'bookmark changes are published in write order during reloads',
    () async {
      await cubit.load(V5List.feed);
      await cubit.load(V5List.bookmarks);
      final changes = <bool>[];
      final subscription = V5FeedCubit.bookmarkChanges.listen((change) {
        changes.add(change.bookmarked);
      });
      addTearDown(subscription.cancel);

      final stale = Completer<NoticeListEntity>();
      repo.nextBookmarks = stale.future;
      final save = cubit.toggleBookmark(repo.notice);
      await Future<void>.delayed(Duration.zero);
      final saved = repo.notice;
      expect(cubit.state.bookmarks.isLoading, isTrue);

      await repo.setBookmark(saved.id, false);
      V5FeedCubit.notifyBookmark(saved.id, false);
      await Future<void>.delayed(Duration.zero);
      stale.complete(NoticeListEntity(total: 1, list: [saved]));
      await save;
      await Future<void>.delayed(Duration.zero);

      expect(changes, [true, false]);
      expect(cubit.state.feed.notices.single.isBookmarked, isFalse);
      expect(cubit.state.bookmarks.notices, isEmpty);
    },
  );

  testWidgets(
    'bookmarks records page views on the first visit and reactivation',
    (tester) async {
      final analytics = _RecordingAnalytics();
      sl.registerSingleton<AnalyticsRepository>(analytics);
      final router = RootStackRouter.build(
        routes: [
          AutoRoute(
            path: '/',
            page: PageInfo('Tabs', builder: (_) => const AutoTabsRouter()),
            children: [
              AutoRoute(
                path: '',
                page: PageInfo('Home', builder: (_) => const SizedBox()),
              ),
              AutoRoute(
                path: 'bookmarks',
                page: PageInfo(
                  'Bookmarks',
                  builder: (_) => const V5BookmarksPage(),
                ),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        TranslationProvider(
          child: BlocProvider.value(
            value: cubit,
            child: MaterialApp.router(
              routerConfig: router.config(
                navigatorObservers: () => [AutoRouteObserver()],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final tabs = router.innerRouterOf<TabsRouter>('Tabs')!;
      expect(analytics.events, isEmpty);

      tabs.setActiveIndex(1);
      await tester.pumpAndSettle();
      const pageView = (EventType.pageview, AnalyticsEvent.bookmarks());
      expect(analytics.events, [pageView]);
      tabs.setActiveIndex(0);
      await tester.pumpAndSettle();
      tabs.setActiveIndex(1);
      await tester.pumpAndSettle();
      expect(analytics.events, [pageView, pageView]);
    },
  );

  testWidgets('a short bookmark page loads the next notice without scrolling', (
    tester,
  ) async {
    repo.saved = [repo.notice, NoticeEntity.fromId(2)];
    await cubit.load(V5List.bookmarks);
    expect(cubit.state.bookmarks.notices, hasLength(1));
    await tester.pumpWidget(app(const V5NoticeList(tab: V5List.bookmarks)));
    await tester.pumpAndSettle();
    expect(cubit.state.bookmarks.notices.map((n) => n.id), [0, 2]);
    expect(find.byType(V5NoticeCard), findsNWidgets(2));
  });

  test('saving a bookmark does not block a fire reaction', () async {
    await cubit.load(V5List.feed);
    final card = cubit.state.feed.notices.single;
    await Future.wait([cubit.toggleBookmark(card), cubit.toggleLike(card)]);
    final updated = cubit.state.feed.notices.single;
    expect(updated.isBookmarked, isTrue);
    expect(updated.likes, 1);
  });

  testWidgets('deadline stays right aligned for short and long names', (
    tester,
  ) async {
    for (final name in ['A', 'Long author name ' * 10]) {
      final now = DateTime.now();
      final notice = NoticeModel(
        id: 1,
        views: 0,
        createdAt: now,
        publishedAt: now,
        currentDeadline: now.add(const Duration(hours: 80)),
        title: 'Title',
        content: 'Body',
        reactions: const [],
        author: AuthorModel(name: name, uuid: 'a'),
        category: NoticeCategory.etc,
      );
      await tester.pumpWidget(
        app(
          SizedBox(
            width: 288,
            child: V5NoticeCard(
              notice: notice,
              onOpen: () {},
              onLike: () {},
              onBookmark: () {},
              onShare: () {},
            ),
          ),
        ),
      );
      final right = tester.getTopRight(find.byType(V5NoticeCard)).dx;
      expect(
        tester.getCenter(find.text('D - 3')).dx,
        closeTo(right - 16 - 55 / 2, 0.5),
      );
    }
  });

  testWidgets('feed shows a compact card and switches to general notices', (
    tester,
  ) async {
    await cubit.load(V5List.feed);
    await tester.pumpWidget(app(const V5FeedPage()));
    expect(find.text('2024 seminar'), findsOneWidget);
    expect(find.text('Welcome'), findsOneWidget);
    expect(find.text('인기'), findsNothing);
    await tester.tap(
      find.descendant(
        of: find.byType(SingleChildScrollView),
        matching: find.text('일반'),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.calls.last.$1, NoticeType.general);
  });

  testWidgets('empty bookmarks explain how to add a notice', (tester) async {
    await cubit.load(V5List.bookmarks);
    await tester.pumpWidget(app(const V5NoticeList(tab: V5List.bookmarks)));
    expect(find.text('북마크한 공지가 없어요'), findsOneWidget);
  });

  testWidgets('footer taps never open the notice', (tester) async {
    final actions = <String>[];
    await tester.pumpWidget(
      app(
        V5NoticeCard(
          notice: repo.notice,
          onOpen: () => actions.add('open'),
          onShare: () => actions.add('share'),
          onLike: () => actions.add('like'),
          onBookmark: () => actions.add('bookmark'),
        ),
      ),
    );
    final likeRect = tester.getRect(
      find.bySemanticsIdentifier('notice.card.0.like'),
    );
    final bookmarkRect = tester.getRect(
      find.bySemanticsIdentifier('notice.card.0.bookmark'),
    );
    final shareRect = tester.getRect(
      find.bySemanticsIdentifier('notice.card.0.share'),
    );
    expect(tester.getSize(find.byType(V5FlameIcon)), const Size(28, 28));
    expect(likeRect.width, greaterThanOrEqualTo(48));
    expect(likeRect.height, greaterThanOrEqualTo(48));
    expect(bookmarkRect.height, greaterThanOrEqualTo(48));
    expect(shareRect.height, greaterThanOrEqualTo(48));
    expect(bookmarkRect.right, lessThanOrEqualTo(shareRect.left));

    await tester.tapAt(likeRect.topLeft + const Offset(4, 4));
    await tester.tapAt(bookmarkRect.topLeft + const Offset(4, 4));
    await tester.tapAt(shareRect.bottomRight - const Offset(4, 4));
    await tester.tap(find.text('2024 seminar'));
    expect(actions, ['like', 'bookmark', 'share', 'open']);
  });

  testWidgets('category tab widths and positions stay fixed across switches', (
    tester,
  ) async {
    await cubit.load(V5List.feed);
    await tester.pumpWidget(app(const V5FeedPage()));
    final labels = ['전체', '학사·하우스', '모집', '행사', '일반', '마감임박'];
    final chipBar = find.byType(SingleChildScrollView);
    Finder tabBox(String label) => find
        .ancestor(
          of: find.descendant(of: chipBar, matching: find.text(label)),
          matching: find.byType(GestureDetector),
        )
        .first;
    Map<String, Rect> measure() => {
      for (final label in labels) label: tester.getRect(tabBox(label)),
    };
    final initial = measure();
    for (final rect in initial.values) {
      expect(rect.height, greaterThanOrEqualTo(44));
    }
    for (final label in ['모집', '행사', '일반', '학사·하우스', '전체']) {
      await tester.tap(find.descendant(of: chipBar, matching: find.text(label)));
      await tester.pump();
      final current = measure();
      for (final key in labels) {
        expect(current[key]!.width, initial[key]!.width);
      }
    }
  });

  testWidgets('search handles entry, results, empty results and clear', (
    tester,
  ) async {
    await tester.pumpWidget(app(const V5SearchPage()));
    await tester.pump();
    expect(find.text('검색 키워드를 입력해 보세요'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isTrue);
    for (final query in ['2024', '2027']) {
      await tester.enterText(find.byType(TextField), query);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(
        find.text(query == '2024' ? '2024 seminar' : '‘2027’에 대한 검색 결과가 없어요'),
        findsOneWidget,
      );
    }
    await tester.tap(find.bySemanticsLabel('지우기'));
    await tester.pumpAndSettle();
    expect(find.text('검색 키워드를 입력해 보세요'), findsOneWidget);
    expect(repo.calls.length, 2);
  });

  for (final (label, event) in [
    ('refresh', const NoticeListEvent.refresh()),
    ('pagination', const NoticeListEvent.loadMore()),
  ]) {
    testWidgets('search retains results and offers retry after failed $label', (
      tester,
    ) async {
      repo.searchTotal = 2;
      await tester.pumpWidget(app(const V5SearchPage()));
      await tester.enterText(find.byType(TextField), '2024');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      final result = find.text('2024 seminar');
      expect(result, findsOneWidget);

      repo.failList = true;
      tester.element(result).read<NoticeListBloc>().add(event);
      await tester.pumpAndSettle();
      expect(result, findsOneWidget);
      expect(
        find.ancestor(of: result, matching: find.byType(InkWell)),
        findsOneWidget,
      );
      final retry = find.widgetWithText(TextButton, '다시 시도');
      expect(retry, findsOneWidget);
      expect(repo.calls.last, (
        NoticeType.all,
        label == 'pagination' ? 1 : null,
        '2024',
      ));

      repo.failList = false;
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(repo.calls.last, (
        NoticeType.all,
        label == 'pagination' ? 1 : null,
        '2024',
      ));
      expect(result, findsOneWidget);
      expect(retry, findsNothing);
    });
  }

  group('API contracts & Academic + House Union merge', () {
    const houseUuid = 'd4663f15-d7c8-4e31-926b-74cb4cedded0';
    const otherUuid = '11111111-1111-4111-8111-111111111111';

    NoticeEntity noticeItem({
      required int id,
      required DateTime createdAt,
      required String authorUuid,
      String authorName = '작성자',
      NoticeCategory category = NoticeCategory.academic,
    }) => NoticeEntity(
      id: id,
      views: 0,
      langs: const [Language.ko],
      deadline: null,
      currentDeadline: null,
      createdAt: createdAt,
      deletedAt: null,
      tags: const [],
      titles: {Language.ko: 'Notice $id'},
      contents: {Language.ko: 'Body $id'},
      additionalContents: const [],
      reactions: const [],
      author: AuthorEntity(name: authorName, uuid: authorUuid),
      images: const [],
      documents: const [],
      isReminded: false,
      publishedAt: createdAt,
      group: null,
      category: category,
      crawledUrl: null,
      summary: null,
    );

    test('GetNoticesQueryModel serializes authorId as author-id and omits null', () {
      final withAuthor = const GetNoticesQueryModel(
        offset: 0,
        limit: 10,
        authorId: houseUuid,
      ).toJson();
      expect(withAuthor['author-id'], houseUuid);
      expect(withAuthor.containsKey('authorId'), isFalse);

      final withoutAuthor = const GetNoticesQueryModel(offset: 0).toJson();
      expect(withoutAuthor.containsKey('author-id'), isFalse);
    });

    test('TranslateModel & TranslationResultModel match restored /ai/translate contract', () {
      expect(
        const TranslateModel(
          text: '<p>공지</p>',
          targetLang: Language.en,
        ).toJson(),
        {'text': '<p>공지</p>', 'targetLang': 'en'},
      );
      expect(
        const TranslateModel(
          text: '<p>Notice</p>',
          targetLang: Language.ko,
        ).toJson(),
        {'text': '<p>Notice</p>', 'targetLang': 'ko'},
      );
      final parsed = TranslationResultModel.fromJson({
        'text': '<p>Notice</p>',
        'lang': 'en-US',
      });
      expect(parsed.text, '<p>Notice</p>');
    });

    test('ApiChannel defines prod House Union author UUID', () {
      expect(ApiChannel.production.houseUnionAuthorId, houseUuid);
      expect(ApiChannel.staging.houseUnionAuthorId, houseUuid);
    });

    test(
      'academic tab merges ACADEMIC and House Union streams in parallel, deduplicates, and paginates newest-first',
      () async {
        final base = DateTime(2026, 12, 25, 12);
        // 12 academic notices (ids 100..89, even minutes) + shared id 96
        final academicItems = [
          for (var i = 0; i < 12; i++)
            noticeItem(
              id: 100 - i,
              createdAt: base.subtract(Duration(minutes: i * 2)),
              authorUuid: (100 - i) == 96 ? houseUuid : otherUuid,
              authorName: (100 - i) == 96 ? '하우스연합회' : '학사팀',
              category: NoticeCategory.academic,
            ),
        ];
        // 5 House Union notices: id 96 overlaps with academic, plus 4 non-academic interleaved
        final houseItems = [
          noticeItem(
            id: 201,
            createdAt: base.subtract(const Duration(minutes: 1)),
            authorUuid: houseUuid,
            authorName: '하우스연합회',
            category: NoticeCategory.etc,
          ),
          noticeItem(
            id: 202,
            createdAt: base.subtract(const Duration(minutes: 3)),
            authorUuid: houseUuid,
            authorName: '하우스연합회',
            category: NoticeCategory.event,
          ),
          // Duplicate of academic notice #96
          noticeItem(
            id: 96,
            createdAt: base.subtract(const Duration(minutes: 8)),
            authorUuid: houseUuid,
            authorName: '하우스연합회',
            category: NoticeCategory.academic,
          ),
          noticeItem(
            id: 203,
            createdAt: base.subtract(const Duration(minutes: 15)),
            authorUuid: houseUuid,
            authorName: '하우스연합회',
            category: NoticeCategory.recruit,
          ),
          noticeItem(
            id: 204,
            createdAt: base.subtract(const Duration(minutes: 25)),
            authorUuid: houseUuid,
            authorName: '하우스연합회',
            category: NoticeCategory.etc,
          ),
        ];

        final mergedRepo = _AcademicMergeRepo(
          academic: academicItems,
          house: houseItems,
        );
        final mergedCubit = V5FeedCubit(
          mergedRepo,
          houseUnionAuthorId: houseUuid,
        );
        addTearDown(mergedCubit.close);

        await mergedCubit.select(NoticeType.academic);
        // Both streams were requested in parallel on page 1.
        expect(mergedRepo.maxConcurrent, 2);
        expect(mergedRepo.requestedAuthorIds, [houseUuid]);

        final page1 = mergedCubit.state.feed.notices;
        expect(page1, hasLength(10));
        expect(page1.map((n) => n.id).toList(), [
          100, // 0m
          201, // 1m (house)
          99, // 2m
          202, // 3m (house)
          98, // 4m
          97, // 6m
          96, // 8m (deduped)
          95, // 10m
          94, // 12m
          93, // 14m
        ]);
        expect(mergedCubit.state.feed.total, greaterThan(10));

        // Load page 2 via infinite scroll cursor.
        await mergedCubit.load(V5List.feed, more: true);
        final all = mergedCubit.state.feed.notices;
        expect(all.map((n) => n.id).toList(), [
          100,
          201,
          99,
          202,
          98,
          97,
          96,
          95,
          94,
          93,
          203, // 15m (house)
          92, // 16m
          91, // 18m
          90, // 20m
          89, // 22m
          204, // 25m (house)
        ]);
        // Exhausted cleanly: total equals final unique count (12 + 5 - 1 = 16).
        expect(mergedCubit.state.feed.total, 16);

        // Further load-more is a no-op.
        final callsBefore = mergedRepo.totalCalls;
        await mergedCubit.load(V5List.feed, more: true);
        expect(mergedRepo.totalCalls, callsBefore);
      },
    );

    test(
      'academic tab filters out unrelated authors if backend ignores author-id (prod v4.3.5 fallback)',
      () async {
        final base = DateTime(2026, 12, 25, 12);
        final academicItems = [
          noticeItem(
            id: 10,
            createdAt: base.subtract(const Duration(minutes: 2)),
            authorUuid: otherUuid,
            authorName: '학사팀',
            category: NoticeCategory.academic,
          ),
        ];
        // Simulate prod v4.3.5 ignoring `author-id`: returns mixed authors & huge total
        final unfilteredAll = [
          noticeItem(
            id: 50,
            createdAt: base,
            authorUuid: otherUuid,
            authorName: '일반작성자',
            category: NoticeCategory.etc,
          ),
          noticeItem(
            id: 51,
            createdAt: base.subtract(const Duration(minutes: 1)),
            authorUuid: houseUuid,
            authorName: '하우스연합회',
            category: NoticeCategory.etc,
          ),
          noticeItem(
            id: 52,
            createdAt: base.subtract(const Duration(minutes: 3)),
            authorUuid: otherUuid,
            authorName: '동아리',
            category: NoticeCategory.recruit,
          ),
        ];

        final fallbackRepo = _AcademicMergeRepo(
          academic: academicItems,
          house: unfilteredAll,
          houseReportedTotal: 4251,
        );
        final fallbackCubit = V5FeedCubit(
          fallbackRepo,
          houseUnionAuthorId: houseUuid,
        );
        addTearDown(fallbackCubit.close);

        await fallbackCubit.select(NoticeType.academic);
        final notices = fallbackCubit.state.feed.notices;
        // Keeps genuine House Union notice #51 + academic #10, excludes #50 and #52.
        expect(notices.map((n) => n.id).toList(), [51, 10]);
        // Short page (< limit) marks stream exhausted, so total reflects emitted count.
        expect(fallbackCubit.state.feed.total, 2);
      },
    );

    test(
      'unfiltered server fallback continues scanning past mixed first page to find later House Union notices',
      () async {
        final base = DateTime(2026, 12, 25, 12);
        final academicItems = [
          noticeItem(
            id: 10,
            createdAt: base.subtract(const Duration(minutes: 20)),
            authorUuid: otherUuid,
            authorName: '학사팀',
            category: NoticeCategory.academic,
          ),
        ];
        // Page 1 (10 items): all unrelated authors. Page 2: contains House Union #60.
        final unfilteredAll = [
          for (var i = 0; i < 10; i++)
            noticeItem(
              id: 50 + i,
              createdAt: base.subtract(Duration(minutes: i)),
              authorUuid: otherUuid,
              authorName: '일반작성자',
              category: NoticeCategory.etc,
            ),
          noticeItem(
            id: 60,
            createdAt: base.subtract(const Duration(minutes: 15)),
            authorUuid: houseUuid,
            authorName: '하우스연합회',
            category: NoticeCategory.etc,
          ),
          noticeItem(
            id: 61,
            createdAt: base.subtract(const Duration(minutes: 16)),
            authorUuid: otherUuid,
            authorName: '일반작성자',
            category: NoticeCategory.etc,
          ),
        ];

        final fallbackRepo = _AcademicMergeRepo(
          academic: academicItems,
          house: unfilteredAll,
        );
        final fallbackCubit = V5FeedCubit(
          fallbackRepo,
          houseUnionAuthorId: houseUuid,
        );
        addTearDown(fallbackCubit.close);

        await fallbackCubit.select(NoticeType.academic);
        expect(
          fallbackCubit.state.feed.notices.map((n) => n.id).toList(),
          [60, 10],
        );
      },
    );

    test(
      'unfiltered server with no House Union matches respects refill budget and still emits academic notices',
      () async {
        final base = DateTime(2026, 12, 25, 12);
        final academicItems = [
          for (var i = 0; i < 3; i++)
            noticeItem(
              id: 10 + i,
              createdAt: base.subtract(Duration(minutes: i)),
              authorUuid: otherUuid,
              authorName: '학사팀',
              category: NoticeCategory.academic,
            ),
        ];
        final unfilteredAll = [
          for (var i = 0; i < 150; i++)
            noticeItem(
              id: 1000 + i,
              createdAt: base.subtract(Duration(minutes: i)),
              authorUuid: otherUuid,
              authorName: '일반작성자',
              category: NoticeCategory.etc,
            ),
        ];

        final fallbackRepo = _AcademicMergeRepo(
          academic: academicItems,
          house: unfilteredAll,
        );
        final fallbackCubit = V5FeedCubit(
          fallbackRepo,
          houseUnionAuthorId: houseUuid,
        );
        addTearDown(fallbackCubit.close);

        await fallbackCubit.select(NoticeType.academic);
        expect(
          fallbackCubit.state.feed.notices.map((n) => n.id).toList(),
          [10, 11, 12],
        );
        // 1 academic request + at most 10 house refill rounds.
        expect(fallbackRepo.requestedAuthorIds.length, lessThanOrEqualTo(10));
        expect(fallbackCubit.state.feed.total, greaterThan(3));
      },
    );

    test(
      'unfiltered server continues across multiple refill-budget loadMore calls until later House Union notice is found',
      () async {
        final base = DateTime(2026, 12, 25, 12);
        final academicItems = [
          for (var i = 0; i < 3; i++)
            noticeItem(
              id: 10 + i,
              createdAt: base.subtract(Duration(minutes: i)),
              authorUuid: otherUuid,
              authorName: '학사팀',
              category: NoticeCategory.academic,
            ),
        ];
        // 250 raw items where the only House Union notice sits at index 225,
        // beyond two 10-round (100-item) refill budgets.
        final unfilteredAll = [
          for (var i = 0; i < 250; i++)
            noticeItem(
              id: 2000 + i,
              createdAt: base.subtract(Duration(minutes: i + 10)),
              authorUuid: i == 225 ? houseUuid : otherUuid,
              authorName: i == 225 ? '하우스연합회' : '일반작성자',
              category: NoticeCategory.etc,
            ),
        ];

        final fallbackRepo = _AcademicMergeRepo(
          academic: academicItems,
          house: unfilteredAll,
        );
        final fallbackCubit = V5FeedCubit(
          fallbackRepo,
          houseUnionAuthorId: houseUuid,
        );
        addTearDown(fallbackCubit.close);

        // Page 1 (offsets 0..99): 0 house matches, emits 3 academic notices, keeps hasMore.
        await fallbackCubit.select(NoticeType.academic);
        expect(
          fallbackCubit.state.feed.notices.map((n) => n.id).toList(),
          [10, 11, 12],
        );
        expect(fallbackCubit.state.feed.total, greaterThan(3));
        expect(fallbackRepo.requestedAuthorIds.length, 10);

        // 1st loadMore (offsets 100..199): 0 new matches, but cursor progressed so total stays > 3.
        await fallbackCubit.load(V5List.feed, more: true);
        expect(
          fallbackCubit.state.feed.notices.map((n) => n.id).toList(),
          [10, 11, 12],
        );
        expect(fallbackCubit.state.feed.total, greaterThan(3));
        expect(fallbackRepo.requestedAuthorIds.length, 20);

        // 2nd loadMore (offsets 200..249): finds House Union notice #2225 and finishes cleanly.
        await fallbackCubit.load(V5List.feed, more: true);
        expect(
          fallbackCubit.state.feed.notices.map((n) => n.id).toList(),
          [10, 11, 12, 2225],
        );
        expect(fallbackCubit.state.feed.total, 4);
        expect(fallbackRepo.requestedAuthorIds.length, 25);
      },
    );

    testWidgets(
      'V5NoticeList auto-loads past empty unfiltered pages until House Union notice appears and caps empty retries',
      (tester) async {
        final base = DateTime(2026, 12, 25, 12);
        // Zero academic notices; House Union notice #2225 is at raw offset 225.
        final unfilteredWithLaterMatch = [
          for (var i = 0; i < 250; i++)
            noticeItem(
              id: 2000 + i,
              createdAt: base.subtract(Duration(minutes: i + 10)),
              authorUuid: i == 225 ? houseUuid : otherUuid,
              authorName: i == 225 ? '하우스연합회' : '일반작성자',
              category: NoticeCategory.etc,
            ),
        ];
        final matchRepo = _AcademicMergeRepo(
          academic: const [],
          house: unfilteredWithLaterMatch,
        );
        final matchCubit = V5FeedCubit(matchRepo, houseUnionAuthorId: houseUuid);
        addTearDown(matchCubit.close);

        await tester.pumpWidget(
          TranslationProvider(
            child: MaterialApp(
              home: Scaffold(
                body: BlocProvider.value(
                  value: matchCubit,
                  child: const V5NoticeList(tab: V5List.feed),
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(() => matchCubit.select(NoticeType.academic));
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
        }
        await tester.pumpAndSettle();

        expect(find.text('Notice 2225'), findsOneWidget);
        expect(find.text(t.v5.empty), findsNothing);

        // Unfiltered server with zero House Union notices across 1000 items
        // stops auto-loading at the cap and renders the empty state.
        final unfilteredNoMatch = [
          for (var i = 0; i < 1000; i++)
            noticeItem(
              id: 5000 + i,
              createdAt: base.subtract(Duration(minutes: i + 10)),
              authorUuid: otherUuid,
              authorName: '일반작성자',
              category: NoticeCategory.etc,
            ),
        ];
        final emptyRepo = _AcademicMergeRepo(
          academic: const [],
          house: unfilteredNoMatch,
        );
        final emptyCubit = V5FeedCubit(emptyRepo, houseUnionAuthorId: houseUuid);
        addTearDown(emptyCubit.close);

        await tester.pumpWidget(
          TranslationProvider(
            child: MaterialApp(
              home: Scaffold(
                body: BlocProvider.value(
                  value: emptyCubit,
                  child: const V5NoticeList(tab: V5List.feed),
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(() => emptyCubit.select(NoticeType.academic));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
        }
        await tester.pumpAndSettle();

        expect(find.text(t.v5.empty), findsOneWidget);
        // Initial load (10 rounds) + 5 capped empty auto-loads (50 rounds) = 60 requests.
        expect(emptyRepo.requestedAuthorIds.length, 60);
      },
    );

    test(
      'failed load-more preserves cursor state so retry loads remaining items without skipping',
      () async {
        final base = DateTime(2026, 12, 25, 12);
        final academicItems = [
          for (var i = 0; i < 12; i++)
            noticeItem(
              id: 300 - i,
              createdAt: base.subtract(Duration(minutes: i)),
              authorUuid: otherUuid,
              category: NoticeCategory.academic,
            ),
        ];
        final flakyRepo = _AcademicMergeRepo(
          academic: academicItems,
          house: const [],
        );
        final flakyCubit = V5FeedCubit(
          flakyRepo,
          houseUnionAuthorId: houseUuid,
        );
        addTearDown(flakyCubit.close);

        await flakyCubit.select(NoticeType.academic);
        expect(flakyCubit.state.feed.notices, hasLength(10));

        flakyRepo.failNext = true;
        await flakyCubit.load(V5List.feed, more: true);
        expect(
          flakyCubit.state.feed.mapOrNull(error: (_) => true),
          isTrue,
        );

        flakyRepo.failNext = false;
        await flakyCubit.load(V5List.feed, more: true);
        expect(flakyCubit.state.feed.notices, hasLength(12));
        expect(flakyCubit.state.feed.notices.last.id, 289);
      },
    );

    test(
      'bookmark and reaction updates apply to notices buffered for later academic pages',
      () async {
        final base = DateTime(2026, 12, 25, 12);
        final academicItems = [
          for (var i = 0; i < 10; i++)
            noticeItem(
              id: 400 - i,
              createdAt: base.subtract(Duration(minutes: i)),
              authorUuid: otherUuid,
              category: NoticeCategory.academic,
            ),
        ];
        // Older House Union notice buffered during page 1, emitted on page 2.
        final bufferedHouse = noticeItem(
          id: 500,
          createdAt: base.subtract(const Duration(minutes: 30)),
          authorUuid: houseUuid,
          authorName: '하우스연합회',
          category: NoticeCategory.etc,
        ).copyWith(isBookmarked: true);

        final bufferedRepo = _AcademicMergeRepo(
          academic: academicItems,
          house: [bufferedHouse],
        );
        final bufferedCubit = V5FeedCubit(
          bufferedRepo,
          houseUnionAuthorId: houseUuid,
        );
        addTearDown(bufferedCubit.close);

        await bufferedCubit.select(NoticeType.academic);
        expect(bufferedCubit.state.feed.notices.map((n) => n.id), isNot(contains(500)));

        // Simulate bookmark removal and fire reaction change from another screen.
        V5FeedCubit.notifyBookmark(500, false);
        final reacted = bufferedHouse.addReaction(NoticeReaction.like);
        V5FeedCubit.notifyReactions(500, reacted.reactions);
        await Future<void>.delayed(Duration.zero);

        await bufferedCubit.load(V5List.feed, more: true);
        final emitted = bufferedCubit.state.feed.notices.firstWhere(
          (n) => n.id == 500,
        );
        expect(emitted.isBookmarked, isFalse);
        expect(emitted.likes, 1);
      },
    );

    test(
      'deleting a loaded academic notice does not skip one on the next page',
      () async {
        final academic = [
          for (var i = 0; i < 15; i++)
            noticeItem(
              id: 900 + i,
              createdAt: DateTime(2026, 12, 25, 12).subtract(
                Duration(minutes: i),
              ),
              authorUuid: otherUuid,
              category: NoticeCategory.academic,
            ),
        ];
        final merged = V5FeedCubit(
          _AcademicMergeRepo(academic: academic, house: []),
          houseUnionAuthorId: houseUuid,
        );
        addTearDown(merged.close);
        await merged.select(NoticeType.academic);
        expect(merged.state.feed.notices, hasLength(10));

        academic.removeAt(3);
        V5FeedCubit.notifyDeleted(903);
        await Future<void>.delayed(Duration.zero);
        await merged.load(V5List.feed, more: true);

        expect(merged.state.feed.notices.map((n) => n.id), [
          for (var i = 0; i < 15; i++)
            if (i != 3) 900 + i,
        ]);
        expect(merged.state.feed.total, 14);
      },
    );

    test(
      'delete and update broadcasts remove or replace notices across feed, bookmarks, written, and buffered academic cursor',
      () async {
        final base = DateTime(2026, 12, 25, 12);
        final first = noticeItem(
          id: 700,
          createdAt: base,
          authorUuid: otherUuid,
          category: NoticeCategory.academic,
        ).copyWith(isBookmarked: true);
        final buffered = noticeItem(
          id: 701,
          createdAt: base.subtract(const Duration(minutes: 30)),
          authorUuid: houseUuid,
          authorName: '하우스연합회',
          category: NoticeCategory.etc,
        );
        final academicItems = [
          first,
          for (var i = 1; i < 10; i++)
            noticeItem(
              id: 710 + i,
              createdAt: base.subtract(Duration(minutes: i)),
              authorUuid: otherUuid,
              category: NoticeCategory.academic,
            ),
        ];

        final syncRepo = _AcademicMergeRepo(
          academic: academicItems,
          house: [buffered],
          bookmarks: [first],
          written: [first],
        );
        final syncCubit = V5FeedCubit(syncRepo, houseUnionAuthorId: houseUuid);
        addTearDown(syncCubit.close);

        await syncCubit.select(NoticeType.academic);
        await syncCubit.load(V5List.bookmarks);
        await syncCubit.load(V5List.written);

        // Update visible notice #700 and buffered notice #701.
        final updatedFirst = NoticeEntity(
          id: 700,
          views: first.views,
          langs: first.langs,
          deadline: first.deadline,
          currentDeadline: first.currentDeadline,
          createdAt: first.createdAt,
          deletedAt: first.deletedAt,
          tags: first.tags,
          titles: const {Language.ko: '수정된 제목 700'},
          contents: first.contents,
          additionalContents: first.additionalContents,
          reactions: first.reactions,
          author: first.author,
          images: first.images,
          documents: first.documents,
          isReminded: first.isReminded,
          isBookmarked: first.isBookmarked,
          publishedAt: first.publishedAt,
          group: first.group,
          category: first.category,
          crawledUrl: first.crawledUrl,
          summary: first.summary,
        );
        final updatedBuffered = NoticeEntity(
          id: 701,
          views: buffered.views,
          langs: buffered.langs,
          deadline: buffered.deadline,
          currentDeadline: buffered.currentDeadline,
          createdAt: buffered.createdAt,
          deletedAt: buffered.deletedAt,
          tags: buffered.tags,
          titles: const {Language.ko: '수정된 제목 701'},
          contents: buffered.contents,
          additionalContents: buffered.additionalContents,
          reactions: buffered.reactions,
          author: buffered.author,
          images: buffered.images,
          documents: buffered.documents,
          isReminded: buffered.isReminded,
          isBookmarked: buffered.isBookmarked,
          publishedAt: buffered.publishedAt,
          group: buffered.group,
          category: buffered.category,
          crawledUrl: buffered.crawledUrl,
          summary: buffered.summary,
        );
        V5FeedCubit.notifyUpdated(updatedFirst);
        V5FeedCubit.notifyUpdated(updatedBuffered);
        await Future<void>.delayed(Duration.zero);

        expect(
          syncCubit.state.feed.notices.firstWhere((n) => n.id == 700).titles.current,
          '수정된 제목 700',
        );
        expect(
          syncCubit.state.bookmarks.notices.single.titles.current,
          '수정된 제목 700',
        );
        expect(
          syncCubit.state.written.notices.single.titles.current,
          '수정된 제목 700',
        );

        // Delete visible notice #700 -> removed from all three lists.
        V5FeedCubit.notifyDeleted(700);
        await Future<void>.delayed(Duration.zero);
        expect(syncCubit.state.feed.notices.any((n) => n.id == 700), isFalse);
        expect(syncCubit.state.bookmarks.notices, isEmpty);
        expect(syncCubit.state.written.notices, isEmpty);

        // Load next academic page -> buffered #701 carries its updated title.
        await syncCubit.load(V5List.feed, more: true);
        expect(
          syncCubit.state.feed.notices.firstWhere((n) => n.id == 701).titles.current,
          '수정된 제목 701',
        );
      },
    );
  });

  testWidgets(
    'an updated notice preserves raw HTML contents for detail while rendering plain text on its card',
    (tester) async {
      const rawHtml = '<p>첫 줄 &amp; <b>강조</b> &lt;b&gt;안내&lt;/b&gt;</p><p>둘째 줄</p>';
      await cubit.load(V5List.feed);
      V5FeedCubit.notifyUpdated(
        cubit.state.feed.notices.single.copyWith(
          contents: const {Language.ko: rawHtml},
        ),
      );
      await tester.pump();

      // Raw HTML is preserved on the entity so opening detail never re-parses plain text as HTML.
      expect(cubit.state.feed.notices.single.contents[Language.ko], rawHtml);

      await tester.pumpWidget(app(const V5NoticeList(tab: V5List.feed)));
      await tester.pump();
      expect(find.text('첫 줄 & 강조 <b>안내</b>\n둘째 줄'), findsOneWidget);
      expect(find.textContaining('<p>'), findsNothing);
    },
  );

  testWidgets(
    'search results remove deleted notices, reflect edits, and revalidate query matches',
    (tester) async {
      await tester.pumpWidget(app(const V5SearchPage()));
      await tester.enterText(find.byType(TextField), '2024');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('2024 seminar'), findsOneWidget);

      // 1) Updating title so it still matches query updates the row immediately
      // and keeps it after silent revalidation.
      final renamedStillMatching = NoticeModel(
        id: repo.notice.id,
        views: 0,
        createdAt: repo.notice.createdAt,
        publishedAt: repo.notice.publishedAt,
        title: '2024 workshop',
        content: '<p>Updated</p>',
        reactions: const [],
        author: const AuthorModel(name: '작성자', uuid: 'a'),
        category: NoticeCategory.etc,
      );
      repo.notice = renamedStillMatching;
      V5FeedCubit.notifyUpdated(renamedStillMatching);
      await tester.pumpAndSettle();
      expect(find.text('2024 workshop'), findsOneWidget);
      expect(find.text('2024 seminar'), findsNothing);

      // 2) If silent revalidation fails, the in-place updated item stays visible.
      final offlineUpdate = renamedStillMatching.copyWith(
        title: '2024 offline edit',
      );
      repo.failList = true;
      V5FeedCubit.notifyUpdated(offlineUpdate);
      await tester.pumpAndSettle();
      expect(find.text('2024 offline edit'), findsOneWidget);
      expect(find.widgetWithText(TextButton, '다시 시도'), findsNothing);
      repo.failList = false;

      // 3) Updating title so it no longer matches the search query drops it on revalidation.
      final nonMatching = renamedStillMatching.copyWith(title: '2026 retreat');
      repo.notice = nonMatching;
      V5FeedCubit.notifyUpdated(nonMatching);
      await tester.pumpAndSettle();
      expect(find.text('2026 retreat'), findsNothing);
      expect(find.text('‘2024’에 대한 검색 결과가 없어요'), findsOneWidget);

      // 4) Search for the new title, then delete it -> removed immediately and shows empty state.
      await tester.enterText(find.byType(TextField), '2026');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('2026 retreat'), findsOneWidget);

      V5FeedCubit.notifyDeleted(nonMatching.id);
      await tester.pumpAndSettle();
      expect(find.text('2026 retreat'), findsNothing);
      expect(find.text('‘2026’에 대한 검색 결과가 없어요'), findsOneWidget);
    },
  );

  test(
    'out-of-order search revalidation responses cannot overwrite newer results (N3)',
    () async {
      final pending = <Completer<NoticeListEntity>>[];
      final initialNotice = NoticeModel(
        id: 1,
        views: 0,
        createdAt: DateTime(2026),
        publishedAt: DateTime(2026),
        title: '2024 seminar',
        content: 'Body',
        reactions: const [],
        author: const AuthorModel(name: '작성자', uuid: 'a'),
        category: NoticeCategory.etc,
      );
      final orderedRepo = _QueuedSearchRepo(
        initial: NoticeListEntity(total: 1, list: [initialNotice]),
        revalidations: pending,
      );
      final searchBloc = NoticeListBloc(orderedRepo);
      addTearDown(searchBloc.close);

      searchBloc.add(const NoticeListEvent.load(NoticeType.all, query: '2024'));
      await pumpEventQueue();
      expect(searchBloc.state.notices.single.titles.current, '2024 seminar');

      // Two consecutive update notifications fire overlapping revalidations
      // (e.g. editor getFull followed by edit publish).
      V5FeedCubit.notifyUpdated(initialNotice.copyWith(title: '2024 before edit'));
      V5FeedCubit.notifyUpdated(initialNotice.copyWith(title: '2026 after edit'));
      await pumpEventQueue();
      expect(pending, hasLength(2));

      // Second (newer) revalidation finishes first: notice no longer matches '2024'.
      pending[1].complete(NoticeListEntity(total: 0, list: const []));
      await pumpEventQueue();
      expect(searchBloc.state.notices, isEmpty);

      // First (stale pre-edit) revalidation arrives late: must be ignored.
      pending[0].complete(NoticeListEntity(total: 1, list: [initialNotice]));
      await pumpEventQueue();
      expect(searchBloc.state.notices, isEmpty);
    },
  );

  test(
    'failed revalidation while a search is loading leaves loading state cleanly',
    () async {
      final pending = <Completer<NoticeListEntity>>[];
      final initialNotice = NoticeModel(
        id: 1,
        views: 0,
        createdAt: DateTime(2026),
        publishedAt: DateTime(2026),
        title: '2024 seminar',
        content: 'Body',
        reactions: const [],
        author: const AuthorModel(name: '작성자', uuid: 'a'),
        category: NoticeCategory.etc,
      );
      final repo = _ManualListRepo(pending);
      final searchBloc = NoticeListBloc(repo);
      addTearDown(searchBloc.close);

      // Start initial search (stays in _Loading).
      searchBloc.add(const NoticeListEvent.load(NoticeType.all, query: '2024'));
      await pumpEventQueue();
      expect(searchBloc.state.isLoading, isTrue);
      expect(pending, hasLength(1));

      // Update triggers revalidation while initial load is in flight.
      V5FeedCubit.notifyUpdated(initialNotice.copyWith(title: '2024 updated'));
      await pumpEventQueue();
      expect(pending, hasLength(2));

      // Revalidation fails -> bloc must exit _Loading (emit error) instead of hanging.
      pending[1].completeError(StateError('offline'));
      await pumpEventQueue();
      expect(searchBloc.state.isLoading, isFalse);
      expect(searchBloc.state.mapOrNull(error: (_) => true), isTrue);

      // Late initial search response is ignored.
      pending[0].complete(NoticeListEntity(total: 1, list: [initialNotice]));
      await pumpEventQueue();
      expect(searchBloc.state.isLoading, isFalse);
    },
  );

  test(
    'syncUpdated during an in-flight non-search refresh is not reverted by the stale response',
    () async {
      final pending = <Completer<NoticeListEntity>>[];
      final oldNotice = NoticeModel(
        id: 1,
        views: 0,
        createdAt: DateTime(2026),
        publishedAt: DateTime(2026),
        title: 'Old title',
        content: 'Body',
        reactions: const [],
        author: const AuthorModel(name: '작성자', uuid: 'a'),
        category: NoticeCategory.etc,
      );
      final repo = _ManualListRepo(pending);
      final listBloc = NoticeListBloc(repo);
      addTearDown(listBloc.close);

      listBloc.add(const NoticeListEvent.load(NoticeType.all));
      await pumpEventQueue();
      pending[0].complete(NoticeListEntity(total: 1, list: [oldNotice]));
      await pumpEventQueue();
      expect(listBloc.state.notices.single.titles.current, 'Old title');

      // Start refresh, then receive an updated title before refresh finishes.
      listBloc.add(const NoticeListEvent.refresh());
      await pumpEventQueue();
      V5FeedCubit.notifyUpdated(oldNotice.copyWith(title: 'New title'));
      await pumpEventQueue();

      // Refresh returns stale server snapshot -> new title must stay.
      pending[1].complete(NoticeListEntity(total: 1, list: [oldNotice]));
      await pumpEventQueue();
      expect(listBloc.state.notices.single.titles.current, 'New title');
    },
  );

  testWidgets(
    'retry button after failed pagination keeps page 1 and retries load(more: true)',
    (tester) async {
      final first = NoticeModel(
        id: 101,
        views: 0,
        createdAt: DateTime(2026, 12, 25, 12),
        publishedAt: DateTime(2026, 12, 25, 12),
        title: '첫 번째 공지',
        content: '본문 1',
        reactions: const [],
        author: const AuthorModel(name: '작성자', uuid: 'a'),
        category: NoticeCategory.etc,
      );
      final second = NoticeModel(
        id: 102,
        views: 0,
        createdAt: DateTime(2026, 12, 25, 11),
        publishedAt: DateTime(2026, 12, 25, 11),
        title: '두 번째 공지',
        content: '본문 2',
        reactions: const [],
        author: const AuthorModel(name: '작성자', uuid: 'a'),
        category: NoticeCategory.etc,
      );
      repo.feedItems = [first, second];

      await cubit.load(V5List.feed);
      expect(cubit.state.feed.notices, [first]);

      repo.failList = true;
      await cubit.load(V5List.feed, more: true);
      expect(cubit.state.feed.mapOrNull(error: (_) => true), isTrue);

      await tester.pumpWidget(app(const V5NoticeList(tab: V5List.feed)));
      await tester.pump();
      expect(find.text('첫 번째 공지'), findsOneWidget);
      final retry = find.widgetWithText(TextButton, '다시 시도');
      expect(retry, findsOneWidget);

      repo.failList = false;
      await tester.tap(retry);
      await tester.pumpAndSettle();

      // Must retry from offset 1 (more: true), NOT reset to offset 0!
      expect(repo.calls.last, (NoticeType.all, 1, null));
      expect(cubit.state.feed.notices.map((n) => n.id), [101, 102]);
      expect(find.text('첫 번째 공지'), findsOneWidget);
      expect(find.text('두 번째 공지'), findsOneWidget);
      expect(retry, findsNothing);
    },
  );

  test(
    'loadMore does not supersede an in-flight search revalidation',
    () async {
      final pending = <Completer<NoticeListEntity>>[];
      final noticeA = NoticeModel(
        id: 1,
        views: 0,
        createdAt: DateTime(2026),
        publishedAt: DateTime(2026),
        title: '2024 seminar',
        content: 'Body A',
        reactions: const [],
        author: const AuthorModel(name: '작성자', uuid: 'a'),
        category: NoticeCategory.etc,
      );
      final noticeB = NoticeModel(
        id: 2,
        views: 0,
        createdAt: DateTime(2026),
        publishedAt: DateTime(2026),
        title: '2024 workshop',
        content: 'Body B',
        reactions: const [],
        author: const AuthorModel(name: '작성자', uuid: 'a'),
        category: NoticeCategory.etc,
      );
      final searchRepo = _QueuedSearchRepo(
        initial: NoticeListEntity(total: 2, list: [noticeA]),
        revalidations: pending,
      );
      final searchBloc = NoticeListBloc(searchRepo);
      addTearDown(searchBloc.close);

      searchBloc.add(const NoticeListEvent.load(NoticeType.all, query: '2024'));
      await pumpEventQueue();
      expect(searchBloc.state.notices.map((n) => n.id), [1]);

      // Edit makes A stop matching -> revalidation starts.
      V5FeedCubit.notifyUpdated(noticeA.copyWith(title: '2026 seminar'));
      await pumpEventQueue();
      expect(pending, hasLength(1));

      // Pagination attempted during revalidation must be ignored.
      searchBloc.add(const NoticeListEvent.loadMore());
      await pumpEventQueue();
      expect(pending, hasLength(1));

      // Revalidation completes with B -> replaces list cleanly.
      pending.single.complete(NoticeListEntity(total: 1, list: [noticeB]));
      await pumpEventQueue();
      expect(searchBloc.state.notices.map((n) => n.id), [2]);
      expect(searchBloc.state.total, 1);
    },
  );

  test(
    'deleting the last loaded notice refills the tab when more notices remain on the server',
    () async {
      final first = NoticeModel(
        id: 201,
        views: 0,
        createdAt: DateTime(2026, 12, 25, 12),
        publishedAt: DateTime(2026, 12, 25, 12),
        title: '첫 번째 공지',
        content: '본문 1',
        reactions: const [],
        author: const AuthorModel(name: '작성자', uuid: 'a'),
        category: NoticeCategory.etc,
      );
      final second = NoticeModel(
        id: 202,
        views: 0,
        createdAt: DateTime(2026, 12, 25, 11),
        publishedAt: DateTime(2026, 12, 25, 11),
        title: '두 번째 공지',
        content: '본문 2',
        reactions: const [],
        author: const AuthorModel(name: '작성자', uuid: 'a'),
        category: NoticeCategory.etc,
      );
      repo.feedItems = [first, second];

      await cubit.load(V5List.feed);
      expect(cubit.state.feed.notices.map((n) => n.id), [201]);
      expect(cubit.state.feed.total, 2);

      // Server now only has `second`. Deleting `first` leaves empty loaded list
      // with total == 1, so the cubit must automatically refill the tab.
      repo.feedItems = [second];
      V5FeedCubit.notifyDeleted(201);
      await pumpEventQueue();

      expect(cubit.state.feed.notices.map((n) => n.id), [202]);
      expect(cubit.state.feed.total, 1);
    },
  );

  test(
    'in-flight like toggle blocks competing toggle on another V5FeedCubit so rollback restores server state',
    () async {
      final gateA = Completer<NoticeEntity>();
      final repoA = _DeferredLikeRepo(gateA);
      final repoB = _DeferredLikeRepo(Completer<NoticeEntity>());
      final cubitA = V5FeedCubit(repoA);
      final cubitB = V5FeedCubit(repoB);
      addTearDown(cubitA.close);
      addTearDown(cubitB.close);

      await cubitA.load(V5List.written);
      await cubitB.load(V5List.feed);
      final initial = cubitA.state.written.notices.single;
      expect(initial.reacted(NoticeReaction.like), isFalse);

      // Cubit A starts liking notice #1 -> broadcasts optimistic liked state to B.
      final futureA = cubitA.toggleLike(initial);
      await pumpEventQueue();
      expect(
        cubitB.state.feed.notices.single.reacted(NoticeReaction.like),
        isTrue,
      );

      // Cubit A closes while request A is still in-flight; B tries to toggle
      // the optimistic state, which must be ignored while A is pending.
      await cubitA.close();
      await cubitB.toggleLike(cubitB.state.feed.notices.single);
      expect(repoB.calls, 0);

      // Request A fails -> rolls back B to original unliked state cleanly.
      gateA.completeError(StateError('network error'));
      await expectLater(futureA, throwsStateError);
      await pumpEventQueue();
      expect(
        cubitB.state.feed.notices.single.reacted(NoticeReaction.like),
        isFalse,
      );
    },
  );

  testWidgets('V5DeadlineChip updates from D-Day to overdue once deadline passes', (
    tester,
  ) async {
    var current = DateTime(2026, 12, 28, 12, 0, 0);
    final deadline = current.add(const Duration(seconds: 5));

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: V5DeadlineChip(deadline, now: () => current),
          ),
        ),
      ),
    );
    expect(find.text('D-Day'), findsOneWidget);
    expect(find.text(t.v5.deadlineClosed), findsNothing);

    current = deadline.add(const Duration(milliseconds: 2));
    await tester.pump(const Duration(seconds: 5, milliseconds: 2));

    expect(find.text('D-Day'), findsNothing);
    expect(find.text(t.v5.deadlineClosed), findsOneWidget);
  });
}

class _DeferredLikeRepo extends Fake implements NoticeRepository {
  _DeferredLikeRepo(this.likeCompleter);

  final Completer<NoticeEntity> likeCompleter;
  int calls = 0;

  static final _notice = NoticeModel(
    id: 909,
    views: 0,
    createdAt: DateTime(2026),
    publishedAt: DateTime(2026),
    title: 'Shared notice',
    content: 'Body',
    reactions: const [],
    author: const AuthorModel(name: '작성자', uuid: 'a'),
    category: NoticeCategory.etc,
  );

  @override
  Future<NoticeListEntity> getNotices({
    int? offset,
    int? limit,
    String? search,
    List<String> tags = const [],
    NoticeType type = NoticeType.all,
    String? groupId,
    String? authorId,
  }) async => NoticeListEntity(total: 1, list: [_notice]);

  @override
  Future<NoticeEntity> addReaction(int id, String emoji) {
    calls++;
    return likeCompleter.future;
  }

  @override
  Future<NoticeEntity> removeReaction(int id, String emoji) {
    calls++;
    return likeCompleter.future;
  }
}

class _AcademicMergeRepo extends Fake implements NoticeRepository {
  _AcademicMergeRepo({
    required this.academic,
    required this.house,
    this.bookmarks = const [],
    this.written = const [],
    this.houseReportedTotal,
  });

  final List<NoticeEntity> academic;
  final List<NoticeEntity> house;
  final List<NoticeEntity> bookmarks;
  final List<NoticeEntity> written;
  final int? houseReportedTotal;
  final requestedAuthorIds = <String>[];
  int totalCalls = 0;
  int _inFlight = 0;
  int maxConcurrent = 0;
  bool failNext = false;

  @override
  Future<NoticeListEntity> getBookmarks({int offset = 0}) async =>
      NoticeListEntity(
        total: bookmarks.length,
        list: bookmarks.skip(offset).toList(),
      );

  @override
  Future<NoticeListEntity> getNotices({
    int? offset,
    int? limit,
    String? search,
    List<String> tags = const [],
    NoticeType type = NoticeType.all,
    String? groupId,
    String? authorId,
  }) async {
    totalCalls++;
    _inFlight++;
    if (_inFlight > maxConcurrent) maxConcurrent = _inFlight;
    try {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      if (failNext) {
        throw StateError('transient failure');
      }
      final start = offset ?? 0;
      final count = limit ?? 10;
      if (authorId != null) {
        requestedAuthorIds.add(authorId);
        final slice = house.skip(start).take(count).toList();
        return NoticeListEntity(
          total: houseReportedTotal ?? house.length,
          list: slice,
        );
      }
      if (type == NoticeType.academic) {
        final slice = academic.skip(start).take(count).toList();
        return NoticeListEntity(total: academic.length, list: slice);
      }
      if (type == NoticeType.written) {
        final slice = written.skip(start).take(count).toList();
        return NoticeListEntity(total: written.length, list: slice);
      }
      return NoticeListEntity(total: 0, list: const []);
    } finally {
      _inFlight--;
    }
  }
}

class _QueuedSearchRepo extends Fake implements NoticeRepository {
  _QueuedSearchRepo({
    required this.initial,
    required this.revalidations,
  });

  final NoticeListEntity initial;
  final List<Completer<NoticeListEntity>> revalidations;
  bool _initialServed = false;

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
    if (!_initialServed) {
      _initialServed = true;
      return Future.value(initial);
    }
    final completer = Completer<NoticeListEntity>();
    revalidations.add(completer);
    return completer.future;
  }
}

class _ManualListRepo extends Fake implements NoticeRepository {
  _ManualListRepo(this.requests);

  final List<Completer<NoticeListEntity>> requests;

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
    final completer = Completer<NoticeListEntity>();
    requests.add(completer);
    return completer.future;
  }
}
