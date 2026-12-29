import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/date_time.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_experience_sheet.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_lottie.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_navigation_bar.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_survey_banner.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_time_ago.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/route_entrance.dart';
import 'package:ziggle/app/modules/core/data/repositories/mock_analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/enums/api_channel.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/data/models/author_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_model.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_list_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_write_draft_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_category.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/draft_save_repository.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_copy_link_repository.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_share_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_list_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_write_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/cubit/copy_link_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/cubit/share_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_author_menu.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_category_tag.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_deadline_chip.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_detail_page.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_page.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_notice_card.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_search_page.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/write/v5_preview_page.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';
import 'package:ziggle/app/modules/user/data/repositories/v5_survey_repository.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/modules/user/domain/repositories/user_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/gen/fonts.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

class _FakeNoticeRepo extends Fake
    implements
        NoticeRepository,
        DraftSaveRepository,
        NoticeShareRepository,
        NoticeCopyLinkRepository {
  _FakeNoticeRepo([this.notices = const []]);

  List<NoticeEntity> notices;
  int? totalOverride;
  int loadCalls = 0;
  Completer<void>? nextLoadGate;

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
    loadCalls++;
    final gate = nextLoadGate;
    if (gate != null) {
      nextLoadGate = null;
      await gate.future;
    }
    final total = totalOverride ?? notices.length;
    if ((offset ?? 0) > 0) return NoticeListEntity(total: total, list: const []);
    return NoticeListEntity(total: total, list: notices);
  }

  @override
  Future<NoticeWriteDraftEntity?> getDraft({int? noticeId}) async => null;
}

class _StubUserBloc extends UserBloc {
  _StubUserBloc({String uuid = 'user-1', String name = '지글학생'})
    : super(_FakeUserRepo(), sl()) {
    emit(
      UserState.done(
        UserEntity(
          uuid: uuid,
          name: name,
          email: 'student@gist.ac.kr',
          studentId: '20260000',
          consent: DateTime(2026),
        ),
      ),
    );
  }
}

class _FakeUserRepo extends Fake implements UserRepository {
  @override
  Stream<UserEntity?> get me => const Stream.empty();
}

class _FakeSettings extends Fake implements HiveSettingRepository {
  @override
  bool useV5 = true;
}

NoticeModel _makeNotice({
  int id = 1,
  String title = '테스트 공지 제목',
  String content = '본문 내용입니다.',
  String authorName = '인포팀',
  String authorUuid = 'author-1',
  NoticeCategory category = NoticeCategory.recruit,
  DateTime? createdAt,
  DateTime? deadline,
  List<String> tags = const ['태그1'],
}) {
  final ts = createdAt ?? DateTime(2026, 12, 20, 14, 20);
  return NoticeModel(
    id: id,
    views: 10,
    langs: const [Language.ko],
    deadline: deadline,
    currentDeadline: deadline,
    createdAt: ts,
    publishedAt: ts,
    tags: tags,
    title: title,
    content: content,
    reactions: const [],
    author: AuthorModel(name: authorName, uuid: authorUuid),
    category: category,
  );
}

Widget _wrapApp(
  Widget child, {
  AppLocale locale = AppLocale.ko,
  double textScale = 1.0,
  List<BlocProvider<dynamic>> providers = const [],
}) {
  Widget app = MaterialApp(
    locale: locale == AppLocale.jp ? const Locale('ja') : locale.flutterLocale,
    supportedLocales: const [
      Locale('en'),
      Locale('ko'),
      Locale('ja'),
      Locale('ru'),
    ],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: Scaffold(body: child),
  );
  if (providers.isNotEmpty) {
    app = MultiBlocProvider(providers: providers, child: app);
  }
  return TranslationProvider(
    child: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: app,
    ),
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
    LocaleSettings.setPluralResolver(
      locale: AppLocale.ko,
      cardinalResolver: (n, {few, many, one, other, two, zero}) =>
          other ?? '$n',
    );
  });

  setUp(() async {
    await sl.reset();
    await LocaleSettings.setLocale(AppLocale.ko);
    sl.registerSingleton<AnalyticsRepository>(MockAnalyticsRepository());
  });

  tearDown(() async {
    V5NavigationBar.debugIsNative = null;
    await sl.reset();
  });

  group('V5CategoryTag resolution and styling', () {
    test('house union author overrides recruit category to house, club maps to general', () {
      final houseUuid = ApiChannel.byMode().houseUnionAuthorId;
      expect(
        V5NoticeCategory.resolve(
          _makeNotice(authorUuid: houseUuid, category: NoticeCategory.recruit),
        ),
        V5NoticeCategory.house,
      );
      expect(
        V5NoticeCategory.resolve(_makeNotice(category: NoticeCategory.club)),
        V5NoticeCategory.general,
      );
      expect(
        V5NoticeCategory.resolve(_makeNotice(category: NoticeCategory.etc)),
        V5NoticeCategory.general,
      );
      expect(
        V5NoticeCategory.resolve(_makeNotice(category: NoticeCategory.academic)),
        V5NoticeCategory.academic,
      );
      expect(
        V5NoticeCategory.resolve(_makeNotice(category: NoticeCategory.recruit)),
        V5NoticeCategory.recruit,
      );
      expect(
        V5NoticeCategory.resolve(_makeNotice(category: NoticeCategory.event)),
        V5NoticeCategory.event,
      );
    });

    testWidgets('renders colors, no hash prefix, and exact M/L heights', (
      tester,
    ) async {
      final houseUuid = ApiChannel.byMode().houseUnionAuthorId;
      await tester.pumpWidget(
        _wrapApp(
          Column(
            children: [
              V5CategoryTag(
                notice: _makeNotice(
                  authorUuid: houseUuid,
                  category: NoticeCategory.recruit,
                ),
              ),
              V5CategoryTag(
                notice: _makeNotice(category: NoticeCategory.club),
                size: V5CategoryTagSize.large,
              ),
            ],
          ),
        ),
      );

      final houseText = tester.widget<Text>(find.text('하우스'));
      expect(find.text('#하우스'), findsNothing);
      expect(houseText.style?.color, V5.categoryHouseFg);
      expect(houseText.style?.letterSpacing, 0);
      expect(
        tester.getSize(find.byType(V5CategoryTag).first).height,
        24,
      );

      final generalText = tester.widget<Text>(find.text('일반'));
      expect(generalText.style?.color, V5.categoryGeneralFg);
      expect(
        tester.getSize(find.byType(V5CategoryTag).last).height,
        31,
      );
    });
  });

  group('V5DeadlineChip three states', () {
    testWidgets('renders D - 12 in orange BithumbGothic, D-Day in orange Pretendard, closed in gray Pretendard with white fill', (
      tester,
    ) async {
      final now = DateTime(2026, 12, 1, 12, 0);
      await tester.pumpWidget(
        _wrapApp(
          Column(
            children: [
              V5DeadlineChip(
                now.add(const Duration(days: 12, hours: 3)),
                now: () => now,
              ),
              V5DeadlineChip(
                now.add(const Duration(hours: 5)),
                now: () => now,
              ),
              V5DeadlineChip(
                now.subtract(const Duration(minutes: 1)),
                now: () => now,
              ),
            ],
          ),
        ),
      );

      final chips = tester.widgetList<Container>(
        find.descendant(
          of: find.byType(V5DeadlineChip),
          matching: find.byType(Container),
        ),
      ).toList();

      final remainingText = tester.widget<Text>(find.text('D - 12'));
      expect(remainingText.style?.color, V5.orange500);
      expect(remainingText.style?.fontFamily, FontFamily.bithumbGothic);
      expect((chips[0].decoration! as BoxDecoration).color, V5.orange50);
      expect((chips[0].decoration! as BoxDecoration).border, isNull);

      final todayText = tester.widget<Text>(find.text('D-Day'));
      expect(todayText.style?.color, V5.orange500);
      expect(todayText.style?.fontFamily, 'Pretendard');
      expect((chips[1].decoration! as BoxDecoration).color, V5.orange50);
      expect((chips[1].decoration! as BoxDecoration).border, isNull);

      final closedText = tester.widget<Text>(find.text('마감'));
      expect(closedText.style?.color, V5.gray600);
      expect(closedText.style?.fontFamily, 'Pretendard');
      expect((chips[2].decoration! as BoxDecoration).color, V5.white);
      expect(
        (chips[2].decoration! as BoxDecoration).border,
        Border.all(color: V5.gray200),
      );
    });
  });

  group('v5TimeAgo boundaries across all 4 locales', () {
    final now = DateTime(2026, 12, 29, 12, 0);

    test('handles exact boundaries 6d/7d/29d/30d/364d/365d and negative clamp in ko, en, jp, ru', () async {
      final ko = await AppLocale.ko.build(
        cardinalResolver: (n, {few, many, one, other, two, zero}) =>
            other ?? '$n',
      );
      final en = await AppLocale.en.build();
      final jp = await AppLocale.jp.build();
      final ru = await AppLocale.ru.build();

      String fmt(Translations t, Duration ago) =>
          v5TimeAgoWith(t, now.subtract(ago), now: now);

      // Negative diff clamps to 0 seconds.
      expect(fmt(ko, const Duration(minutes: -5)), '0초 전');
      expect(fmt(en, const Duration(minutes: -5)), '0 seconds ago');
      expect(fmt(jp, const Duration(minutes: -5)), '0秒前');
      expect(fmt(ru, const Duration(minutes: -5)), '0 секунд назад');

      // 6 days vs 7 days
      expect(fmt(ko, const Duration(days: 6)), '6일 전');
      expect(fmt(ko, const Duration(days: 7)), '1주 전');
      expect(fmt(en, const Duration(days: 6)), '6 days ago');
      expect(fmt(en, const Duration(days: 7)), '1 week ago');
      expect(fmt(jp, const Duration(days: 6)), '6日前');
      expect(fmt(jp, const Duration(days: 7)), '1週間前');
      expect(fmt(ru, const Duration(days: 6)), '6 дней назад');
      expect(fmt(ru, const Duration(days: 7)), '1 неделю назад');

      // 29 days vs 30 days
      expect(fmt(ko, const Duration(days: 29)), '4주 전');
      expect(fmt(ko, const Duration(days: 30)), '1달 전');
      expect(fmt(en, const Duration(days: 29)), '4 weeks ago');
      expect(fmt(en, const Duration(days: 30)), '1 month ago');
      expect(fmt(jp, const Duration(days: 29)), '4週間前');
      expect(fmt(jp, const Duration(days: 30)), '1か月前');
      expect(fmt(ru, const Duration(days: 29)), '4 недель назад');
      expect(fmt(ru, const Duration(days: 30)), '1 месяц назад');

      // 364 days (capped at 11 months) vs 365 days (1 year)
      expect(fmt(ko, const Duration(days: 364)), '11달 전');
      expect(fmt(ko, const Duration(days: 365)), '1년 전');
      expect(fmt(en, const Duration(days: 364)), '11 months ago');
      expect(fmt(en, const Duration(days: 365)), '1 year ago');
      expect(fmt(jp, const Duration(days: 364)), '11か月前');
      expect(fmt(jp, const Duration(days: 365)), '1年前');
      expect(fmt(ru, const Duration(days: 364)), '11 месяцев назад');
      expect(fmt(ru, const Duration(days: 365)), '1 год назад');

      // Russian plural forms: one / few / many
      expect(fmt(ru, const Duration(days: 60)), '2 месяца назад');
      expect(fmt(ru, const Duration(days: 150)), '5 месяцев назад');
      expect(fmt(ru, const Duration(days: 365 * 2)), '2 года назад');
      expect(fmt(ru, const Duration(days: 365 * 5)), '5 лет назад');
    });

    testWidgets('legacy getTimeAgo (117주 전) and notice.dDay.overdue (기한 지남) remain unchanged', (
      tester,
    ) async {
      late String legacyTimeAgo;
      late String legacyOverdue;
      await tester.pumpWidget(
        _wrapApp(
          Builder(
            builder: (context) {
              legacyTimeAgo = DateTime.now()
                  .subtract(const Duration(days: 117 * 7 + 1))
                  .getTimeAgo(context);
              legacyOverdue = context.t.notice.dDay.overdue;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(legacyTimeAgo, '117주 전');
      expect(legacyOverdue, '기한 지남');
    });
  });

  group('Detail timestamp and draft vs edit preview', () {
    testWidgets('V5DetailContent shows formatted local timestamp + relative time and large category tag', (
      tester,
    ) async {
      final createdAt = DateTime.now().subtract(const Duration(days: 10));
      final repo = _FakeNoticeRepo();
      final notice = _makeNotice(
        createdAt: createdAt,
        category: NoticeCategory.academic,
        tags: const ['수강신청'],
      );
      await tester.pumpWidget(
        _wrapApp(
          RouteEntrance(
            animation: const AlwaysStoppedAnimation(0.0),
            child: V5DetailContent(notice: notice),
          ),
          providers: [
            BlocProvider(create: (_) => NoticeBloc(repo, sl(), initial: notice)),
            BlocProvider(create: (_) => ShareCubit(repo)),
            BlocProvider(create: (_) => CopyLinkCubit(repo)),
            BlocProvider<UserBloc>(create: (_) => _StubUserBloc()),
          ],
        ),
      );
      await tester.pump();

      final expectedDate = DateFormat('yyyy.MM.dd. HH:mm').format(
        createdAt.toLocal(),
      );
      final timestampFinder = find.text('$expectedDate · 1주 전');
      expect(timestampFinder, findsOneWidget);
      final timestampText = tester.widget<Text>(timestampFinder);
      final rootSpan = timestampText.textSpan! as TextSpan;
      expect(rootSpan.style?.fontWeight, FontWeight.w400);
      expect(rootSpan.style?.fontSize, 14);
      expect(rootSpan.style?.height, 20 / 14);
      expect(rootSpan.style?.color, V5.gray600);
      expect(rootSpan.style?.letterSpacing, 0);
      final spans = rootSpan.children!.cast<TextSpan>();
      expect(spans[0].text, expectedDate);
      expect(spans[1].text, ' · ');
      expect(spans[1].style?.color, V5.gray400);
      expect(spans[2].text, '1주 전');
      expect(spans[2].style?.fontWeight, FontWeight.w700);
      expect(spans[2].style?.fontSize, 14);
      expect(spans[2].style?.height, 20 / 14);
      expect(spans[2].style?.color, V5.gray900);
      expect(spans[2].style?.letterSpacing, 0);
      expect(find.byType(V5CategoryTag), findsOneWidget);
      expect(find.text('학사'), findsOneWidget);
      expect(find.text('#학사'), findsNothing);
      expect(find.text('#수강신청'), findsOneWidget);
    });

    testWidgets('V5PreviewPage shows 방금 전 for new draft and real timestamp for edit preview, and long-title card preview sheet scrolls with Close visible', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(393, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = _FakeNoticeRepo();
      final userBloc = _StubUserBloc();
      addTearDown(() => unawaited(userBloc.close()));

      final longTitle = '아주 긴 공지 제목입니다 ' * 25;
      final draft = NoticeWriteDraftEntity(
        titles: {Language.ko: longTitle},
        bodies: const {Language.ko: '미리보기 본문'},
        type: NoticeType.recruit,
      );
      final writeBloc = NoticeWriteBloc(repo, repo)
        ..add(NoticeWriteEvent.replaceDraft(draft));
      addTearDown(() => unawaited(writeBloc.close()));
      await tester.pump();
      expect(writeBloc.state.draft.titles[Language.ko], longTitle);

      // 1. New notice preview -> 방금 전 only
      await tester.pumpWidget(
        _wrapApp(
          const RouteEntrance(
            animation: AlwaysStoppedAnimation(0.0),
            child: V5PreviewPage(editing: false),
          ),
          providers: [
            BlocProvider<UserBloc>.value(value: userBloc),
            BlocProvider<NoticeWriteBloc>.value(value: writeBloc),
            BlocProvider<ShareCubit>(create: (_) => ShareCubit(repo)),
            BlocProvider<CopyLinkCubit>(create: (_) => CopyLinkCubit(repo)),
          ],
        ),
      );
      await tester.pump();
      final draftTimeFinder = find.text('방금 전');
      expect(draftTimeFinder, findsOneWidget);
      final draftSpan =
          tester.widget<Text>(draftTimeFinder).textSpan! as TextSpan;
      expect(draftSpan.style?.fontWeight, FontWeight.w700);
      expect(draftSpan.style?.fontSize, 14);
      expect(draftSpan.style?.height, 20 / 14);
      expect(draftSpan.style?.color, V5.gray900);
      expect(draftSpan.style?.letterSpacing, 0);
      expect(find.text(longTitle), findsOneWidget);

      // Open feed card preview sheet with long title -> card scrolls and Close stays visible.
      await tester.tap(find.text('피드 카드'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(V5NoticeCard),
          matching: find.text(longTitle),
        ),
        findsOneWidget,
      );
      final cardScroll = tester.widget<SingleChildScrollView>(
        find.ancestor(
          of: find.byType(V5NoticeCard),
          matching: find.byType(SingleChildScrollView),
        ),
      );
      final cardScrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byWidget(cardScroll),
          matching: find.byType(Scrollable),
        ),
      );
      expect(cardScrollable.position.maxScrollExtent, greaterThan(0));
      final closeFinder = find.text('닫기');
      expect(closeFinder, findsOneWidget);
      final closeRect = tester.getRect(closeFinder);
      expect(closeRect.bottom, lessThanOrEqualTo(568));
      await tester.tap(closeFinder);
      await tester.pumpAndSettle();

      // 2. Edit preview -> actual formatted published timestamp
      final originalDate = DateTime.now().subtract(const Duration(days: 14));
      final existing = _makeNotice(
        createdAt: originalDate,
        category: NoticeCategory.recruit,
      );
      final noticeBloc = NoticeBloc(repo, sl(), initial: existing);
      addTearDown(() => unawaited(noticeBloc.close()));
      await tester.pumpWidget(
        _wrapApp(
          const RouteEntrance(
            animation: AlwaysStoppedAnimation(0.0),
            child: V5PreviewPage(editing: true),
          ),
          providers: [
            BlocProvider<UserBloc>.value(value: userBloc),
            BlocProvider<NoticeWriteBloc>.value(value: writeBloc),
            BlocProvider<NoticeBloc>.value(value: noticeBloc),
            BlocProvider<ShareCubit>(create: (_) => ShareCubit(repo)),
            BlocProvider<CopyLinkCubit>(create: (_) => CopyLinkCubit(repo)),
          ],
        ),
      );
      await tester.pump();
      final expectedDate = DateFormat('yyyy.MM.dd. HH:mm').format(
        originalDate.toLocal(),
      );
      final editTimeFinder = find.text('$expectedDate · 2주 전');
      expect(editTimeFinder, findsOneWidget);
      final editRootSpan =
          tester.widget<Text>(editTimeFinder).textSpan! as TextSpan;
      expect(editRootSpan.style?.fontWeight, FontWeight.w400);
      expect(editRootSpan.style?.color, V5.gray600);
      final editSpans = editRootSpan.children!.cast<TextSpan>();
      expect(editSpans[1].style?.color, V5.gray400);
      expect(editSpans[2].text, '2주 전');
      expect(editSpans[2].style?.fontWeight, FontWeight.w700);
      expect(editSpans[2].style?.color, V5.gray900);
    });

    testWidgets('House Union new draft preview shows House tag in detail and card without author menu, regular account keeps selected tag, and fromDraft default keeps empty uuid', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final houseUuid = ApiChannel.byMode().houseUnionAuthorId;
      const draft = NoticeWriteDraftEntity(
        titles: {Language.ko: '신규 하우스 모집 공지'},
        bodies: {Language.ko: '본문 내용'},
        type: NoticeType.recruit,
      );

      // Default NoticeEntity.fromDraft preserves empty uuid for legacy UI.
      final legacyDraftEntity = NoticeEntity.fromDraft(
        draft: draft,
        user: UserEntity(
          uuid: houseUuid,
          name: '하우스연합회',
          email: 'house@gist.ac.kr',
          studentId: null,
          consent: DateTime(2026),
        ),
      );
      expect(legacyDraftEntity.author.uuid, isEmpty);

      // 1. House Union account -> detail & card preview show '하우스' and no V5AuthorMenu.
      final repo = _FakeNoticeRepo();
      final houseUserBloc = _StubUserBloc(uuid: houseUuid, name: '하우스연합회');
      addTearDown(() => unawaited(houseUserBloc.close()));
      final writeBloc = NoticeWriteBloc(repo, repo)
        ..add(const NoticeWriteEvent.replaceDraft(draft));
      addTearDown(() => unawaited(writeBloc.close()));
      await tester.pump();

      await tester.pumpWidget(
        _wrapApp(
          const RouteEntrance(
            animation: AlwaysStoppedAnimation(0.0),
            child: V5PreviewPage(editing: false),
          ),
          providers: [
            BlocProvider<UserBloc>.value(value: houseUserBloc),
            BlocProvider<NoticeWriteBloc>.value(value: writeBloc),
            BlocProvider<ShareCubit>(create: (_) => ShareCubit(repo)),
            BlocProvider<CopyLinkCubit>(create: (_) => CopyLinkCubit(repo)),
          ],
        ),
      );
      await tester.pump();

      final detailTag = tester.widget<V5CategoryTag>(
        find.byType(V5CategoryTag),
      );
      expect(detailTag.category, V5NoticeCategory.house);
      expect(find.text('하우스'), findsOneWidget);
      expect(find.text('모집'), findsNothing);
      expect(find.byType(V5AuthorMenu), findsNothing);

      // Open feed card preview sheet -> card also shows '하우스'.
      await tester.tap(find.text('피드 카드'));
      await tester.pumpAndSettle();
      final cardTag = tester.widget<V5CategoryTag>(
        find.descendant(
          of: find.byType(V5NoticeCard),
          matching: find.byType(V5CategoryTag),
        ),
      );
      expect(cardTag.category, V5NoticeCategory.house);
      expect(
        find.descendant(
          of: find.byType(V5NoticeCard),
          matching: find.text('하우스'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('닫기'));
      await tester.pumpAndSettle();

      // 2. Regular account -> detail & card preview show selected category ('모집') and no V5AuthorMenu.
      final regularUserBloc = _StubUserBloc(uuid: 'user-regular', name: '일반작성자');
      addTearDown(() => unawaited(regularUserBloc.close()));
      await tester.pumpWidget(
        KeyedSubtree(
          key: const ValueKey('regular-preview'),
          child: _wrapApp(
            const RouteEntrance(
              animation: AlwaysStoppedAnimation(0.0),
              child: V5PreviewPage(editing: false),
            ),
            providers: [
              BlocProvider<UserBloc>.value(value: regularUserBloc),
              BlocProvider<NoticeWriteBloc>.value(value: writeBloc),
              BlocProvider<ShareCubit>(create: (_) => ShareCubit(repo)),
              BlocProvider<CopyLinkCubit>(create: (_) => CopyLinkCubit(repo)),
            ],
          ),
        ),
      );
      await tester.pump();

      final regularDetailTag = tester.widget<V5CategoryTag>(
        find.byType(V5CategoryTag),
      );
      expect(regularDetailTag.category, V5NoticeCategory.recruit);
      expect(find.text('모집'), findsOneWidget);
      expect(find.text('하우스'), findsNothing);
      expect(find.byType(V5AuthorMenu), findsNothing);

      await tester.tap(find.text('피드 카드'));
      await tester.pumpAndSettle();
      final regularCardTag = tester.widget<V5CategoryTag>(
        find.descendant(
          of: find.byType(V5NoticeCard),
          matching: find.byType(V5CategoryTag),
        ),
      );
      expect(regularCardTag.category, V5NoticeCategory.recruit);
      await tester.tap(find.text('닫기'));
      await tester.pumpAndSettle();
    });
  });

  group('Long titles without ellipsis (card and search)', () {
    testWidgets('card and search show full multi-line titles without maxLines', (
      tester,
    ) async {
      final longTitle = '매우 긴 제목 테스트 문장입니다. ' * 6;
      final notice = _makeNotice(title: longTitle, content: '');
      final repo = _FakeNoticeRepo([notice]);
      sl.registerFactory<NoticeListBloc>(() => NoticeListBloc(repo));

      await tester.pumpWidget(
        _wrapApp(
          V5NoticeCard(
            notice: notice,
            onOpen: () {},
            onLike: () {},
            onBookmark: () {},
            onShare: () {},
          ),
        ),
      );
      final cardTitle = tester.widget<Text>(find.text(longTitle));
      expect(cardTitle.maxLines, isNull);
      expect(cardTitle.overflow, isNull);

      await tester.pumpWidget(_wrapApp(const V5SearchPage()));
      await tester.enterText(find.byType(TextField), '매우');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      final searchTitle = tester.widget<Text>(find.text(longTitle));
      expect(searchTitle.maxLines, isNull);
      expect(searchTitle.overflow, isNull);
    });
  });

  group('Category chips scroll hints and collapsible feed header', () {
    testWidgets('arrows reflect start, middle, end, wide screen, arrow tap, and hidden chip selection', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = _FakeNoticeRepo([_makeNotice()]);
      final cubit = V5FeedCubit(repo);
      addTearDown(() => unawaited(cubit.close()));
      await cubit.load(V5List.feed);

      await tester.pumpWidget(
        _wrapApp(
          const V5FeedPage(),
          providers: [
            BlocProvider<V5FeedCubit>.value(value: cubit),
            BlocProvider<ShareCubit>(create: (_) => ShareCubit(repo)),
            BlocProvider<UserBloc>(create: (_) => _StubUserBloc()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final leftArrow = find.bySemanticsLabel('이전 카테고리 보기');
      final rightArrow = find.bySemanticsLabel('다음 카테고리 보기');

      // Start: right only
      expect(leftArrow, findsNothing);
      expect(rightArrow, findsOneWidget);

      // Tap right arrow -> scrolls to end -> left only
      await tester.tap(rightArrow);
      await tester.pumpAndSettle();
      expect(leftArrow, findsOneWidget);
      expect(rightArrow, findsNothing);

      // Narrow viewport 320px -> middle shows BOTH arrows
      await tester.binding.setSurfaceSize(const Size(320, 568));
      await tester.pumpAndSettle();
      final chipScroll = tester.widget<SingleChildScrollView>(
        find.byType(SingleChildScrollView),
      );
      final maxExtent = chipScroll.controller!.position.maxScrollExtent;
      chipScroll.controller!.jumpTo(maxExtent / 2);
      await tester.pumpAndSettle();
      expect(leftArrow, findsOneWidget);
      expect(rightArrow, findsOneWidget);

      // Tap left arrow -> scrolls back to start -> right only
      await tester.tap(leftArrow);
      await tester.pumpAndSettle();
      expect(leftArrow, findsNothing);
      expect(rightArrow, findsOneWidget);

      // Selecting a chip near right fade scrolls it clear of fade
      cubit.select(NoticeType.deadline);
      await tester.pumpAndSettle();
      expect(chipScroll.controller!.offset, greaterThan(0));

      // Wide screen where all chips fit -> neither arrow shown
      await tester.binding.setSurfaceSize(const Size(900, 852));
      await tester.pumpAndSettle();
      expect(leftArrow, findsNothing);
      expect(rightArrow, findsNothing);
    });

    testWidgets('scroll hint arrows fade over 200ms, block touch & semantics while fading out, and respect disableAnimations', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = _FakeNoticeRepo([_makeNotice()]);
      final cubit = V5FeedCubit(repo);
      addTearDown(() => unawaited(cubit.close()));
      await cubit.load(V5List.feed);

      await tester.pumpWidget(
        _wrapApp(
          const V5FeedPage(),
          providers: [
            BlocProvider<V5FeedCubit>.value(value: cubit),
            BlocProvider<ShareCubit>(create: (_) => ShareCubit(repo)),
            BlocProvider<UserBloc>(create: (_) => _StubUserBloc()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final rightArrowSemantics = find.bySemanticsLabel('다음 카테고리 보기');
      final leftArrowSemantics = find.bySemanticsLabel('이전 카테고리 보기');

      // AnimatedOpacity instances for left (0) and right (1) hints.
      final opacities = find.byType(AnimatedOpacity);
      expect(opacities, findsNWidgets(2));
      expect(
        tester.widget<AnimatedOpacity>(opacities.at(0)).duration,
        const Duration(milliseconds: 200),
      );
      expect(
        tester.widget<AnimatedOpacity>(opacities.at(1)).curve,
        Curves.easeOut,
      );

      // Scroll chips to the end immediately -> right hint begins 200ms fade-out,
      // left hint begins 200ms fade-in.
      final chipScroll = tester.widget<SingleChildScrollView>(
        find.byType(SingleChildScrollView),
      );
      chipScroll.controller!.jumpTo(
        chipScroll.controller!.position.maxScrollExtent,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Mid-fade-out: right hint is excluded from semantics and touch immediately.
      expect(rightArrowSemantics, findsNothing);
      expect(leftArrowSemantics, findsOneWidget);
      final rightRender = tester.renderObject<RenderAnimatedOpacity>(
        opacities.at(1),
      );
      expect(rightRender.opacity.value, inExclusiveRange(0.0, 1.0));
      // Right arrow widget subtree is not hit-testable while fading out;
      // tapping the rightmost chip ('마감임박') underneath succeeds.
      expect(
        find.descendant(
          of: opacities.at(1),
          matching: find.byType(GestureDetector),
        ).hitTestable(),
        findsNothing,
      );
      await tester.tap(find.text('마감임박'));
      await tester.pumpAndSettle();
      expect(cubit.state.category, NoticeType.deadline);
      expect(rightRender.opacity.value, 0.0);

      // With MediaQuery.disableAnimations = true, duration becomes Duration.zero
      // and opacity switches immediately without intermediate frames.
      await tester.pumpWidget(
        _wrapApp(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(393, 852),
              disableAnimations: true,
            ),
            child: const V5FeedPage(),
          ),
          providers: [
            BlocProvider<V5FeedCubit>.value(value: cubit),
            BlocProvider<ShareCubit>(create: (_) => ShareCubit(repo)),
            BlocProvider<UserBloc>(create: (_) => _StubUserBloc()),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final instantOpacities = find.byType(AnimatedOpacity);
      expect(
        tester.widget<AnimatedOpacity>(instantOpacities.at(0)).duration,
        Duration.zero,
      );
      expect(
        tester.widget<AnimatedOpacity>(instantOpacities.at(1)).duration,
        Duration.zero,
      );
    });

    testWidgets('scrolling collapses top bar, pins chips with bottom hairline, restores at top, and supports pull-to-refresh', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final notices = List.generate(
        12,
        (i) => _makeNotice(id: i + 1, title: '피드 공지 $i'),
      );
      final repo = _FakeNoticeRepo(notices);
      final cubit = V5FeedCubit(repo);
      addTearDown(() => unawaited(cubit.close()));
      await cubit.load(V5List.feed);

      await tester.pumpWidget(
        _wrapApp(
          const V5FeedPage(),
          providers: [
            BlocProvider<V5FeedCubit>.value(value: cubit),
            BlocProvider<ShareCubit>(create: (_) => ShareCubit(repo)),
            BlocProvider<UserBloc>(create: (_) => _StubUserBloc()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // At top: logo visible, no hairline border under pinned header.
      expect(find.bySemanticsLabel('zgl'), findsOneWidget);
      final chipBar = find.byType(SingleChildScrollView);
      final headerBox = find.ancestor(
        of: chipBar,
        matching: find.byType(DecoratedBox),
      );
      bool hasHairline() => tester
          .widgetList<DecoratedBox>(headerBox)
          .any(
            (box) =>
                box.decoration is BoxDecoration &&
                (box.decoration as BoxDecoration).border ==
                    const Border(bottom: BorderSide(color: V5.gray200)),
          );
      expect(hasHairline(), isFalse);

      // Scroll down -> top bar collapses (excluded from semantics & hit-test),
      // chips pin at top with hairline.
      final feed = find.byType(CustomScrollView);
      await tester.drag(feed, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('zgl'), findsNothing);
      expect(
        find.byTooltip('공지 검색').hitTestable(),
        findsNothing,
      );
      expect(tester.getTopLeft(chipBar).dy, closeTo(4, 1));
      expect(hasHairline(), isTrue);

      // Scroll slightly UP mid-feed (partial reveal) -> release snaps to fully
      // open, and hairline stays visible mid-feed.
      final partialUp = await tester.startGesture(const Offset(200, 300));
      await partialUp.moveBy(const Offset(0, 20));
      await partialUp.moveBy(const Offset(0, 30));
      await tester.pump();
      expect(tester.getTopLeft(chipBar).dy, inExclusiveRange(4, 54));
      await partialUp.up();
      // Right after releasing (mid-snap, top bar still partially revealed),
      // the search button is hit-testable.
      await tester.pump(const Duration(milliseconds: 30));
      expect(tester.getTopLeft(chipBar).dy, inExclusiveRange(4, 54));
      expect(find.byTooltip('공지 검색').hitTestable(), findsOneWidget);
      await tester.pumpAndSettle();
      // Snapped to fully open mid-feed (top bar height 50 + chipBar top pad 4 = 54)
      // while hairline remains visible because cards are still under header.
      expect(find.bySemanticsLabel('zgl'), findsOneWidget);
      expect(tester.getTopLeft(chipBar).dy, closeTo(54, 1));
      expect(hasHairline(), isTrue);

      // Partial downward drag -> release snaps back to hidden.
      final partialDown = await tester.startGesture(const Offset(200, 300));
      await partialDown.moveBy(const Offset(0, -20));
      await partialDown.moveBy(const Offset(0, -25));
      await tester.pump();
      expect(tester.getTopLeft(chipBar).dy, inExclusiveRange(4, 54));
      await partialDown.up();
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('zgl'), findsNothing);
      expect(tester.getTopLeft(chipBar).dy, closeTo(4, 1));
      expect(hasHairline(), isTrue);

      // Scroll back to top -> top bar returns, hairline disappears.
      await tester.drag(feed, const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('zgl'), findsOneWidget);
      expect(tester.getTopLeft(chipBar).dy, closeTo(54, 1));
      expect(hasHairline(), isFalse);

      // Pull-to-refresh triggers reload.
      final callsBefore = repo.loadCalls;
      await tester.drag(feed, const Offset(0, 220));
      await tester.pumpAndSettle();
      expect(repo.loadCalls, greaterThan(callsBefore));
    });

    testWidgets('widening viewport so chips fit does not trigger extra feed load-more, and narrowing reveals selected chip', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(393, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final notices = List.generate(
        10,
        (i) => _makeNotice(id: i + 1, title: '피드 공지 $i'),
      );
      final repo = _FakeNoticeRepo(notices)..totalOverride = 20;
      final cubit = V5FeedCubit(repo);
      addTearDown(() => unawaited(cubit.close()));
      await cubit.load(V5List.feed);

      await tester.pumpWidget(
        _wrapApp(
          const V5FeedPage(),
          providers: [
            BlocProvider<V5FeedCubit>.value(value: cubit),
            BlocProvider<ShareCubit>(create: (_) => ShareCubit(repo)),
            BlocProvider<UserBloc>(create: (_) => _StubUserBloc()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // Widen viewport so horizontal chip bar maxScrollExtent becomes 0.
      final callsBeforeWiden = repo.loadCalls;
      await tester.binding.setSurfaceSize(const Size(900, 568));
      await tester.pumpAndSettle();
      expect(repo.loadCalls, callsBeforeWiden);

      // Select '마감임박' on wide screen (offset 0), then narrow to 320px ->
      // chip bar reveals '마감임박' automatically after layout narrows.
      final chipBar = find.byType(SingleChildScrollView);
      await tester.tap(
        find.descendant(of: chipBar, matching: find.text('마감임박')),
      );
      await tester.pumpAndSettle();
      await tester.binding.setSurfaceSize(const Size(320, 568));
      await tester.pumpAndSettle();
      final chipScroll = tester.widget<SingleChildScrollView>(chipBar);
      expect(chipScroll.controller!.offset, greaterThan(0));
      final selectedChipRect = tester.getRect(
        find.descendant(of: chipBar, matching: find.text('마감임박')),
      );
      expect(selectedChipRect.right, lessThanOrEqualTo(320));

      // Manual horizontal scroll without dimension change is preserved.
      chipScroll.controller!.jumpTo(0);
      await tester.pumpAndSettle();
      expect(chipScroll.controller!.offset, closeTo(0, 0.5));
    });
  });

  group('No overflow on 320x568 @ 1.5x text scale in en and ru', () {
    for (final locale in [AppLocale.en, AppLocale.ru]) {
      testWidgets('feed, card, search, detail, and experience sheet do not overflow in ${locale.languageCode}', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(const Size(320, 568));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.runAsync(() => LocaleSettings.setLocale(locale));

        final houseUuid = ApiChannel.byMode().houseUnionAuthorId;
        final notices = [
          _makeNotice(
            id: 1,
            title: 'Long multi-line announcement title for narrow screen verification ' * 2,
            content: 'Body text preview for narrow screens and large accessibility fonts.',
            authorName: 'Very Long Organization Author Name',
            authorUuid: houseUuid,
            category: NoticeCategory.recruit,
            createdAt: DateTime.now().subtract(const Duration(days: 330)),
            deadline: DateTime.now().subtract(const Duration(hours: 2)),
          ),
          _makeNotice(
            id: 2,
            title: 'Second notice with active deadline',
            content: 'Details here.',
            authorName: 'Infoteam',
            category: NoticeCategory.academic,
            createdAt: DateTime.now().subtract(const Duration(days: 5)),
            deadline: DateTime.now().add(const Duration(days: 12, hours: 2)),
          ),
        ];
        final repo = _FakeNoticeRepo(notices);
        sl.registerFactory<NoticeListBloc>(() => NoticeListBloc(repo));
        final cubit = V5FeedCubit(repo);
        addTearDown(() => unawaited(cubit.close()));
        await cubit.load(V5List.feed);

        // 1. Feed
        await tester.pumpWidget(
          _wrapApp(
            const V5FeedPage(),
            locale: locale,
            textScale: 1.5,
            providers: [
              BlocProvider<V5FeedCubit>.value(value: cubit),
              BlocProvider<ShareCubit>(create: (_) => ShareCubit(repo)),
              BlocProvider<UserBloc>(create: (_) => _StubUserBloc()),
            ],
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // 2. Search
        await tester.pumpWidget(
          _wrapApp(const V5SearchPage(), locale: locale, textScale: 1.5),
        );
        await tester.enterText(find.byType(TextField), 'Long');
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // 3. Detail
        await tester.pumpWidget(
          _wrapApp(
            RouteEntrance(
              animation: const AlwaysStoppedAnimation(0.0),
              child: V5DetailContent(notice: notices.first),
            ),
            locale: locale,
            textScale: 1.5,
            providers: [
              BlocProvider(
                create: (_) => NoticeBloc(repo, sl(), initial: notices.first),
              ),
              BlocProvider(create: (_) => ShareCubit(repo)),
              BlocProvider(create: (_) => CopyLinkCubit(repo)),
              BlocProvider<UserBloc>(create: (_) => _StubUserBloc()),
            ],
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        // 4. Experience sheet
        await tester.pumpWidget(
          _wrapApp(
            const V5ExperienceSheet(),
            locale: locale,
            textScale: 1.5,
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('V5ExperienceSheet preview card never overlaps tab bar across all 4 locales', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.runAsync(() async {
        final home = Platform.environment['HOME'] ?? '';
        final pretendardPaths = [
          '$home/Library/Fonts/Pretendard-Regular.otf',
          '$home/Library/Fonts/Pretendard-Medium.otf',
          '$home/Library/Fonts/Pretendard-SemiBold.otf',
          '$home/Library/Fonts/Pretendard-Bold.otf',
        ];
        final loader = FontLoader('Pretendard');
        var loaded = 0;
        if (pretendardPaths.every((p) => File(p).existsSync())) {
          for (final p in pretendardPaths) {
            loader.addFont(
              Future.value(ByteData.sublistView(await File(p).readAsBytes())),
            );
            loaded++;
          }
        } else {
          final dartDir = File(Platform.resolvedExecutable).parent.path;
          final fallbackPaths = [
            'assets/fonts/BithumbGothic/BithumbGothic-Basic.otf',
            '$dartDir/../../../artifacts/material_fonts/Roboto-Regular.ttf',
            '$dartDir/../../../artifacts/material_fonts/Roboto-Medium.ttf',
            '$dartDir/../../../artifacts/material_fonts/Roboto-Bold.ttf',
          ];
          for (final p in fallbackPaths) {
            final file = File(p);
            if (file.existsSync()) {
              loader.addFont(
                Future.value(ByteData.sublistView(await file.readAsBytes())),
              );
              loaded++;
            }
          }
        }
        if (loaded == 0) {
          throw StateError('No font fixture could be loaded for overlap test.');
        }
        await loader.load();
      });

      for (final locale in AppLocale.values) {
        await tester.runAsync(() => LocaleSettings.setLocale(locale));
        await tester.pumpWidget(
          _wrapApp(const V5ExperienceSheet(), locale: locale),
        );
        await tester.pump();

        final cardRect = tester.getRect(find.byType(V5NoticeCard));
        final navPillFinder = find.descendant(
          of: find.byType(V5NavigationBar),
          matching: find.byType(DecoratedBox),
        );
        final pillRect = tester.getRect(navPillFinder.first);
        expect(
          cardRect.bottom,
          lessThanOrEqualTo(pillRect.top),
          reason:
              'Card (${cardRect.bottom}) overlapped nav bar pill (${pillRect.top}) in ${locale.languageCode}',
        );
        expect(tester.takeException(), isNull);
      }
    });
  });

  testWidgets('survey banner sits 14px below chips and 8px above first card', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    sl.registerSingleton<HiveSettingRepository>(_FakeSettings());
    final surveyRepo = V5SurveyRepository.inMemory();
    sl.registerSingleton<V5SurveyRepository>(surveyRepo);
    await surveyRepo.recordPublishedNotice();

    final repo = _FakeNoticeRepo([_makeNotice()]);
    final cubit = V5FeedCubit(repo);
    addTearDown(() => unawaited(cubit.close()));
    await cubit.load(V5List.feed);

    await tester.pumpWidget(
      _wrapApp(
        const V5FeedPage(),
        providers: [
          BlocProvider<V5FeedCubit>.value(value: cubit),
          BlocProvider<ShareCubit>(create: (_) => ShareCubit(repo)),
          BlocProvider<UserBloc>(create: (_) => _StubUserBloc()),
        ],
      ),
    );
    await tester.pumpAndSettle();

    final chipRect = tester.getRect(
      find.ancestor(
        of: find.text('전체'),
        matching: find.byType(DecoratedBox),
      ).first,
    );
    final bannerRect = tester.getRect(find.byType(V5SurveyBanner));
    final cardRect = tester.getRect(find.byType(V5NoticeCard));

    expect(bannerRect.top - chipRect.bottom, closeTo(14, 1));
    expect(cardRect.top - bannerRect.bottom, closeTo(8, 1));
  });

  group('Feed pull-to-refresh below fixed header', () {
    testWidgets('keeps logo and chips fixed while pulling, refreshing, scrolling during refresh, and completing', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final notices = List.generate(
        10,
        (i) => _makeNotice(id: i + 1, title: '피드 공지 $i'),
      );
      final repo = _FakeNoticeRepo(notices);
      final cubit = V5FeedCubit(repo);
      addTearDown(() => unawaited(cubit.close()));
      await cubit.load(V5List.feed);

      await tester.pumpWidget(
        _wrapApp(
          const V5FeedPage(),
          providers: [
            BlocProvider<V5FeedCubit>.value(value: cubit),
            BlocProvider<ShareCubit>(create: (_) => ShareCubit(repo)),
            BlocProvider<UserBloc>(create: (_) => _StubUserBloc()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final logo = find.bySemanticsLabel('zgl');
      final chipBar = find.byType(SingleChildScrollView);
      final firstCard = find.byType(V5NoticeCard).first;
      final headerBox = find.ancestor(
        of: chipBar,
        matching: find.byType(DecoratedBox),
      );
      bool hasHairline() => tester
          .widgetList<DecoratedBox>(headerBox)
          .any(
            (box) =>
                box.decoration is BoxDecoration &&
                (box.decoration as BoxDecoration).border ==
                    const Border(bottom: BorderSide(color: V5.gray200)),
          );

      final initialLogoTop = tester.getTopLeft(logo).dy;
      final initialChipTop = tester.getTopLeft(chipBar).dy;
      final initialChipHeaderBottom = tester.getBottomLeft(headerBox.first).dy;
      final initialFirstCardTop = tester.getTopLeft(firstCard).dy;

      // Hold refresh in flight so we can inspect pulling, refreshing, and completion.
      final gate = Completer<void>();
      repo.nextLoadGate = gate;

      // 1. Pulling past 96px trigger distance.
      final pull = await tester.startGesture(const Offset(200, 300));
      await pull.moveBy(const Offset(0, 20));
      await pull.moveBy(const Offset(0, 140));
      await pull.moveBy(const Offset(0, 140));
      await tester.pump();

      expect(tester.getTopLeft(logo).dy, initialLogoTop);
      expect(tester.getTopLeft(chipBar).dy, initialChipTop);
      expect(hasHairline(), isFalse);
      final indicator = find.byType(V5LoadingIndicator);
      expect(indicator, findsOneWidget);
      expect(
        tester.getTopLeft(indicator).dy,
        greaterThanOrEqualTo(initialChipHeaderBottom),
      );
      expect(
        tester.getTopLeft(firstCard).dy,
        greaterThan(initialFirstCardTop),
      );

      // 2. Release -> settles into active refresh (height 56 below chips).
      await pull.up();
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      expect(tester.getTopLeft(logo).dy, initialLogoTop);
      expect(tester.getTopLeft(chipBar).dy, initialChipTop);
      expect(hasHairline(), isFalse);
      expect(indicator, findsOneWidget);
      expect(
        tester.getTopLeft(indicator).dy,
        greaterThanOrEqualTo(initialChipHeaderBottom),
      );
      expect(
        tester.getTopLeft(firstCard).dy,
        closeTo(initialFirstCardTop + 56, 1.0),
      );

      // 3. Scrolling down and back up while refresh is active stays smooth.
      final feed = find.byType(CustomScrollView);
      await tester.drag(feed, const Offset(0, -300));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(logo, findsNothing);
      expect(tester.getTopLeft(chipBar).dy, closeTo(4, 1));
      expect(hasHairline(), isTrue);

      await tester.drag(feed, const Offset(0, 400));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(tester.getTopLeft(logo).dy, initialLogoTop);
      expect(tester.getTopLeft(chipBar).dy, initialChipTop);
      expect(
        tester.getTopLeft(firstCard).dy,
        closeTo(initialFirstCardTop + 56, 1.0),
      );

      // 4. Refresh completes -> collapses without moving logo/chips or jumping.
      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.getTopLeft(logo).dy, initialLogoTop);
      expect(tester.getTopLeft(chipBar).dy, initialChipTop);

      await tester.pumpAndSettle();
      expect(tester.getTopLeft(logo).dy, initialLogoTop);
      expect(tester.getTopLeft(chipBar).dy, initialChipTop);
      expect(indicator, findsNothing);
      expect(tester.getTopLeft(firstCard).dy, closeTo(initialFirstCardTop, 0.5));
      expect(hasHairline(), isFalse);
    });

    testWidgets('pull-to-refresh with survey banner keeps header fixed and pulls banner with notices', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      sl.registerSingleton<HiveSettingRepository>(_FakeSettings());
      final surveyRepo = V5SurveyRepository.inMemory();
      sl.registerSingleton<V5SurveyRepository>(surveyRepo);
      await surveyRepo.recordPublishedNotice();

      final notices = List.generate(
        8,
        (i) => _makeNotice(id: i + 1, title: '배너 피드 공지 $i'),
      );
      final repo = _FakeNoticeRepo(notices);
      final cubit = V5FeedCubit(repo);
      addTearDown(() => unawaited(cubit.close()));
      await cubit.load(V5List.feed);

      await tester.pumpWidget(
        _wrapApp(
          const V5FeedPage(),
          providers: [
            BlocProvider<V5FeedCubit>.value(value: cubit),
            BlocProvider<ShareCubit>(create: (_) => ShareCubit(repo)),
            BlocProvider<UserBloc>(create: (_) => _StubUserBloc()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final logo = find.bySemanticsLabel('zgl');
      final chipBar = find.byType(SingleChildScrollView);
      final headerBox = find.ancestor(
        of: chipBar,
        matching: find.byType(DecoratedBox),
      );
      final banner = find.byType(V5SurveyBanner);
      final firstCard = find.byType(V5NoticeCard).first;

      final initialLogoTop = tester.getTopLeft(logo).dy;
      final initialChipTop = tester.getTopLeft(chipBar).dy;
      final initialChipHeaderBottom = tester.getBottomLeft(headerBox.first).dy;
      final initialBannerTop = tester.getTopLeft(banner).dy;
      final initialFirstCardTop = tester.getTopLeft(firstCard).dy;

      final gate = Completer<void>();
      repo.nextLoadGate = gate;

      // Pulling down: header stays fixed, indicator below chips, banner + card move together.
      final pull = await tester.startGesture(const Offset(200, 350));
      await pull.moveBy(const Offset(0, 20));
      await pull.moveBy(const Offset(0, 140));
      await pull.moveBy(const Offset(0, 140));
      await tester.pump();

      expect(tester.getTopLeft(logo).dy, initialLogoTop);
      expect(tester.getTopLeft(chipBar).dy, initialChipTop);
      final indicator = find.byType(V5LoadingIndicator);
      expect(indicator, findsOneWidget);
      expect(
        tester.getTopLeft(indicator).dy,
        greaterThanOrEqualTo(initialChipHeaderBottom),
      );
      final pulledBannerTop = tester.getTopLeft(banner).dy;
      final pulledFirstCardTop = tester.getTopLeft(firstCard).dy;
      expect(pulledBannerTop, greaterThan(initialBannerTop));
      expect(
        pulledFirstCardTop - pulledBannerTop,
        closeTo(initialFirstCardTop - initialBannerTop, 0.5),
      );

      // Refreshing at rest (56px): header fixed, indicator below chips, banner + card shifted by 56.
      await pull.up();
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(tester.getTopLeft(logo).dy, initialLogoTop);
      expect(tester.getTopLeft(chipBar).dy, initialChipTop);
      expect(
        tester.getTopLeft(indicator).dy,
        greaterThanOrEqualTo(initialChipHeaderBottom),
      );
      expect(tester.getTopLeft(banner).dy, closeTo(initialBannerTop + 56, 1.0));
      expect(
        tester.getTopLeft(firstCard).dy,
        closeTo(initialFirstCardTop + 56, 1.0),
      );

      // Complete refresh -> returns cleanly.
      gate.complete();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(logo).dy, initialLogoTop);
      expect(tester.getTopLeft(chipBar).dy, initialChipTop);
      expect(indicator, findsNothing);
      expect(tester.getTopLeft(banner).dy, closeTo(initialBannerTop, 0.5));
      expect(tester.getTopLeft(firstCard).dy, closeTo(initialFirstCardTop, 0.5));
    });

    testWidgets('completing refresh while scrolled mid-feed does not jump visible notices or pop top bar', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final notices = List.generate(
        15,
        (i) => _makeNotice(id: i + 1, title: '중간 스크롤 공지 $i'),
      );
      final repo = _FakeNoticeRepo(notices);
      final cubit = V5FeedCubit(repo);
      addTearDown(() => unawaited(cubit.close()));
      await cubit.load(V5List.feed);

      await tester.pumpWidget(
        _wrapApp(
          const V5FeedPage(),
          providers: [
            BlocProvider<V5FeedCubit>.value(value: cubit),
            BlocProvider<ShareCubit>(create: (_) => ShareCubit(repo)),
            BlocProvider<UserBloc>(create: (_) => _StubUserBloc()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final gate = Completer<void>();
      repo.nextLoadGate = gate;

      // Start pull-to-refresh.
      final pull = await tester.startGesture(const Offset(200, 300));
      await pull.moveBy(const Offset(0, 20));
      await pull.moveBy(const Offset(0, 140));
      await pull.moveBy(const Offset(0, 140));
      await tester.pump();
      await pull.up();
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }

      // Scroll mid-feed while refresh is still running.
      final feed = find.byType(CustomScrollView);
      await tester.drag(feed, const Offset(0, -350));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      final logo = find.bySemanticsLabel('zgl');
      final chipBar = find.byType(SingleChildScrollView);
      expect(logo, findsNothing);
      expect(tester.getTopLeft(chipBar).dy, closeTo(4, 1));

      // Anchor on a visible notice card mid-screen before completion.
      final anchor = find.text('중간 스크롤 공지 3');
      expect(anchor, findsOneWidget);
      final anchorDyBefore = tester.getTopLeft(anchor).dy;

      // Complete refresh while scrolled mid-feed -> card position & header stay steady.
      gate.complete();
      await tester.pumpAndSettle();
      expect(logo, findsNothing);
      expect(tester.getTopLeft(chipBar).dy, closeTo(4, 1));
      expect(tester.getTopLeft(anchor).dy, closeTo(anchorDyBefore, 1.0));
    });
  });
}
