import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_flame_icon.dart';
import 'package:ziggle/app/modules/notices/data/models/author_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_model.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_list_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_category.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_list_bloc.dart';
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
  bool waitForResponse = false;
  List<NoticeEntity>? saved;

  @override
  Future<NoticeListEntity> getNotices({
    int? offset,
    int? limit,
    String? search,
    List<String> tags = const [],
    NoticeType type = NoticeType.all,
    String? groupId,
  }) async {
    calls.add((type, offset, search));
    if (type == NoticeType.recruit || waitForResponse) return slow.future;
    final items = [
      if (search == null || notice.titles.current.contains(search)) notice,
    ];
    return NoticeListEntity(total: items.length, list: items);
  }

  @override
  Future<void> setBookmark(int id, bool bookmarked) async {
    if (fail) throw StateError('offline');
    notice = notice.copyWith(isBookmarked: bookmarked);
  }

  @override
  Future<NoticeListEntity> getBookmarks({int offset = 0}) async {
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
        closeTo(right - 14 - 55 / 2, 0.5),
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
    await tester.tap(find.text('일반'));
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
    expect(tester.getSize(find.byType(V5FlameIcon)), const Size(32, 32));
    expect(likeRect.width, greaterThanOrEqualTo(48));
    expect(likeRect.height, greaterThanOrEqualTo(48));
    expect(bookmarkRect.size, const Size(48, 48));
    expect(shareRect.size, const Size(48, 48));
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
    final labels = ['전체', '학사 · 하우스', '모집', '행사', '일반', '마감임박'];
    Finder tabBox(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byType(GestureDetector),
    );
    Map<String, Rect> measure() => {
      for (final label in labels) label: tester.getRect(tabBox(label)),
    };
    final initial = measure();
    for (final rect in initial.values) {
      expect(rect.width, greaterThanOrEqualTo(80));
    }
    for (final label in ['모집', '행사', '일반', '학사 · 하우스', '전체']) {
      await tester.tap(find.text(label));
      await tester.pump();
      final current = measure();
      for (final key in labels) {
        expect(current[key]!.width, initial[key]!.width);
        expect(current[key]!.left, initial[key]!.left);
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
}
