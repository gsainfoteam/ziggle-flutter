import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_lottie.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_skeleton.dart';
import 'package:ziggle/app/modules/notices/data/models/author_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_model.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_list_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_category.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_list_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_notice_list.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_search_page.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

class _SlowRepo extends Fake implements NoticeRepository {
  final noticesCompleter = Completer<NoticeListEntity>();

  @override
  Future<NoticeListEntity> getNotices({
    int? offset,
    int? limit,
    String? search,
    List<String> tags = const [],
    NoticeType type = NoticeType.all,
    String? groupId,
    String? authorId,
  }) => noticesCompleter.future;
}

void main() {
  setUpAll(() async {
    await LocaleSettings.setLocale(AppLocale.ko);
  });

  tearDown(() => sl.reset());

  test('decodeDotLottie parses match.lottie dotLottie v2 archive', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final data = await rootBundle.load(Assets.lotties.match);
    final composition = await decodeDotLottie(data.buffer.asUint8List());
    expect(composition, isNotNull);
    expect(composition!.duration.inMilliseconds, greaterThan(0));
  });

  testWidgets('loading button keeps one accessible label and disables tap', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {

    Future<void> pumpButton({required bool loading}) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: V5Button(label: '발행', loading: loading, onPressed: () {}),
        ),
      ),
    );

    final button = find.bySemanticsLabel(RegExp('발행'));
    await pumpButton(loading: false);
    expect(button, findsOneWidget);
    expect(
      tester.getSemantics(button),
      containsSemantics(
        label: '발행',
        isButton: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );

    await pumpButton(loading: true);
    expect(button, findsOneWidget);
    expect(
      tester.getSemantics(button),
      containsSemantics(
        label: '발행',
        isButton: true,
        hasEnabledState: true,
        isEnabled: false,
        hasTapAction: false,
      ),
    );
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('feed and search skeletons keep results scrollable', (
    tester,
  ) async {
    final repo = _SlowRepo();
    sl.registerFactory<NoticeListBloc>(() => NoticeListBloc(repo));
    final cubit = V5FeedCubit(repo);
    addTearDown(cubit.close);
    unawaited(cubit.load(V5List.feed));

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: BlocProvider.value(
              value: cubit,
              child: const V5NoticeList(tab: V5List.feed),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(V5FeedSkeleton), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: ThemeData(platform: TargetPlatform.android),
          home: const V5SearchPage(),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '모집');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(V5SearchSkeleton), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    final primary = PrimaryScrollController.of(
      tester.element(find.byType(V5SearchSkeleton)),
    );
    final notices = List.generate(
      15,
      (i) => NoticeEntity.mock(
        id: i,
        createdAt: DateTime.now(),
        title: 'Notice $i',
        content: 'Body',
      ),
    );
    repo.noticesCompleter.complete(
      NoticeListEntity(total: notices.length, list: notices),
    );
    await tester.pump();
    expect(find.byType(V5SearchSkeleton), findsOneWidget);
    expect(find.text('Notice 0'), findsOneWidget);
    expect(primary.positions, hasLength(1));
    primary.jumpTo(40);
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
  });

  testWidgets('loading button shows V5LoadingIndicator', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: V5Button(label: '발행', loading: true, onPressed: null),
        ),
      ),
    );
    expect(find.byType(V5LoadingIndicator), findsOneWidget);
    expect(tester.getSize(find.byType(V5LoadingIndicator)), const Size(24, 24));
  });

  testWidgets(
    'v5 feed uses V5SliverRefreshControl with match.lottie instead of RefreshIndicator',
    (tester) async {
      final repo = _SlowRepo();
      final cubit = V5FeedCubit(repo);
      addTearDown(cubit.close);
      unawaited(cubit.load(V5List.feed));
      final sample = NoticeModel(
        id: 1,
        views: 1,
        createdAt: DateTime.now(),
        title: '공지',
        content: '<p>본문</p>',
        reactions: const [],
        author: const AuthorModel(name: '인포팀', uuid: 'u1'),
        category: NoticeCategory.recruit,
        publishedAt: DateTime.now(),
      );
      repo.noticesCompleter.complete(
        NoticeListEntity(total: 1, list: [sample]),
      );

      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: BlocProvider.value(
                value: cubit,
                child: const V5NoticeList(tab: V5List.feed),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(RefreshIndicator), findsNothing);
      expect(
        find.byType(V5SliverRefreshControl, skipOffstage: false),
        findsOneWidget,
      );
      expect(find.byType(AnimatedSwitcher), findsWidgets);

      // Dragging down reveals V5LoadingIndicator (match.lottie).
      final gesture = await tester.startGesture(const Offset(200, 200));
      await gesture.moveBy(const Offset(0, 140));
      await tester.pump();
      expect(find.byType(V5LoadingIndicator), findsOneWidget);
      await gesture.up();
      await tester.pumpAndSettle();
    },
  );
}
