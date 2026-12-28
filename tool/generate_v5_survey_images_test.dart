import 'dart:io';
import 'dart:ui' as ui;

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_navigation_bar.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_navigation_bar.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_pressable.dart';
import 'package:ziggle/app/modules/core/data/repositories/mock_analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/data/models/author_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_reaction_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_write_draft_model.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_list_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_write_draft_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_category.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/ai_repository.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/draft_save_repository.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_copy_link_repository.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_share_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/ai_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_list_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_write_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/cubit/copy_link_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/cubit/share_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/pages/category_page.dart';
import 'package:ziggle/app/modules/notices/presentation/pages/feed_page.dart';
import 'package:ziggle/app/modules/notices/presentation/pages/notice_write_body_page.dart';
import 'package:ziggle/app/modules/notices/presentation/pages/notice_write_config_page.dart';
import 'package:ziggle/app/modules/notices/presentation/pages/notice_write_consent_page.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_detail_actions.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_page.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/write/v5_compose_page.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/write/v5_options_page.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/modules/user/domain/repositories/user_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/app/values/palette.dart';
import 'package:ziggle/app/values/theme.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/fonts.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

/// Generates the 12 comparison screenshots (6 old/new pairs) for the v5
/// feedback surveys into `assets/images/v5_survey/`.
///
/// Run from the repository root:
///   flutter test tool/generate_v5_survey_images_test.dart
///
/// Output specs:
/// - Aspect ratio: 155:290 (465 x 870 px at 3x logical card size)
/// - Fictional notices only (no real names, emails, or production notices)
/// - Real Korean Pretendard, BithumbGothic, TossFace, and MaterialIcons fonts
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const logicalWidth = 393.0;
  const pixelRatio = 465.0 / logicalWidth;
  const logicalHeight = 870.0 / pixelRatio;

  final outDir = Directory('assets/images/v5_survey');
  final now = DateTime.now();

  List<NoticeEntity> fictionalNotices() => [
    NoticeModel(
      id: 101,
      views: 128,
      langs: const [Language.ko],
      deadline: now.add(const Duration(days: 3, hours: 6)),
      currentDeadline: now.add(const Duration(days: 3, hours: 6)),
      createdAt: now.subtract(const Duration(minutes: 25)),
      tags: const ['인포팀', '모집'],
      title: '2026 봄학기 신규 부원 모집 안내',
      content: '지스트 학생들의 더 나은 캠퍼스 생활을 함께 만들어 갈 부원을 모집합니다. 지원 일정과 활동 내용을 확인해 주세요.',
      author: const AuthorModel(name: '인포팀', uuid: 'mock-infoteam'),
      category: NoticeCategory.recruit,
      publishedAt: now.subtract(const Duration(minutes: 25)),
      isBookmarked: true,
      reactions: [
        NoticeReactionModel(
          emoji: NoticeReaction.like.emoji,
          count: 18,
          isReacted: true,
        ),
        NoticeReactionModel(
          emoji: NoticeReaction.surprised.emoji,
          count: 6,
          isReacted: false,
        ),
        NoticeReactionModel(
          emoji: NoticeReaction.thinking.emoji,
          count: 4,
          isReacted: false,
        ),
      ],
    ),
    NoticeModel(
      id: 102,
      views: 94,
      langs: const [Language.ko],
      deadline: now.add(const Duration(days: 5, hours: 2)),
      currentDeadline: now.add(const Duration(days: 5, hours: 2)),
      createdAt: now.subtract(const Duration(hours: 2)),
      tags: const ['학사'],
      title: '2026학년도 1학기 수강 정정 기간 안내',
      content: '수강 신청 변경 기간 및 유의사항을 안내드립니다. 기한 내 포털에서 신청을 완료해 주세요.',
      author: const AuthorModel(name: '학사지원팀', uuid: 'mock-academic'),
      category: NoticeCategory.academic,
      publishedAt: now.subtract(const Duration(hours: 2)),
      reactions: [
        NoticeReactionModel(
          emoji: NoticeReaction.like.emoji,
          count: 9,
          isReacted: false,
        ),
      ],
    ),
    NoticeModel(
      id: 103,
      views: 215,
      langs: const [Language.ko],
      deadline: now.add(const Duration(days: 2, hours: 4)),
      currentDeadline: now.add(const Duration(days: 2, hours: 4)),
      createdAt: now.subtract(const Duration(hours: 5)),
      tags: const ['행사', '동아리'],
      title: '봄맞이 캠퍼스 버스킹 참가 팀 모집',
      content: '잔디광장에서 함께 공연할 학내 동아리 및 개인 참가자를 기다립니다.',
      author: const AuthorModel(name: '총학생회', uuid: 'mock-council'),
      category: NoticeCategory.event,
      publishedAt: now.subtract(const Duration(hours: 5)),
      reactions: [
        NoticeReactionModel(
          emoji: NoticeReaction.like.emoji,
          count: 24,
          isReacted: false,
        ),
      ],
    ),
    NoticeModel(
      id: 104,
      views: 67,
      langs: const [Language.ko],
      deadline: now.add(const Duration(days: 6, hours: 3)),
      currentDeadline: now.add(const Duration(days: 6, hours: 3)),
      createdAt: now.subtract(const Duration(hours: 9)),
      tags: const ['봉사', '모집'],
      title: '주말 지역아동센터 교육 봉사자 모집',
      content: '아이들과 함께할 따뜻한 멘토를 모집합니다. 관심 있는 학생들의 많은 참여 바랍니다.',
      author: const AuthorModel(name: '봉사동아리', uuid: 'mock-volunteer'),
      category: NoticeCategory.recruit,
      publishedAt: now.subtract(const Duration(hours: 9)),
      reactions: [
        NoticeReactionModel(
          emoji: NoticeReaction.like.emoji,
          count: 7,
          isReacted: false,
        ),
      ],
    ),
  ];

  final fictionalDraftModel = NoticeWriteDraftModel(
    titles: const {Language.ko: '2026 봄학기 신규 부원 모집 안내'},
    bodies: const {
      Language.ko:
          '지스트 학생들의 더 나은 캠퍼스 생활을 함께 만들어 갈 부원을 모집합니다.<br/><br/>일정: 3월 10일 ~ 3월 18일<br/>지원 방법: 온라인 신청서 작성',
    },
    type: NoticeType.recruit,
    deadline: now.add(const Duration(days: 3, hours: 6)),
    tags: const ['인포팀', '모집'],
  );

  final fictionalDraftEntity = NoticeWriteDraftEntity(
    titles: fictionalDraftModel.titles,
    bodies: fictionalDraftModel.bodies,
    type: fictionalDraftModel.type,
    deadline: fictionalDraftModel.deadline,
    tags: fictionalDraftModel.tags,
  );

  late _FakeSettings settings;
  late _FakeRepo repo;

  setUpAll(() async {
    await initializeDateFormatting('ko_KR');
    await LocaleSettings.setLocale(AppLocale.ko);
    LocaleSettings.setPluralResolver(
      locale: AppLocale.ko,
      cardinalResolver: (n, {few, many, one, other, two, zero}) =>
          other ?? '$n',
    );
    await _loadRealFonts();
    if (!outDir.existsSync()) {
      outDir.createSync(recursive: true);
    }
  });

  setUp(() async {
    await sl.reset();
    settings = _FakeSettings();
    repo = _FakeRepo(fictionalNotices(), fictionalDraftModel);
    sl
      ..registerSingleton<AnalyticsRepository>(MockAnalyticsRepository())
      ..registerSingleton<HiveSettingRepository>(settings)
      ..registerSingleton<NoticeRepository>(repo)
      ..registerFactory(() => NoticeListBloc(repo))
      ..registerFactory(() => NoticeWriteBloc(repo, repo))
      ..registerFactory(() => AiBloc(repo));
  });

  tearDown(() async {
    await sl.reset();
  });

  Future<void> capture(
    WidgetTester tester,
    String filename,
    Widget child, {
    bool settle = true,
  }) async {
    final boundaryKey = GlobalKey();
    final router = _SinglePageRouter(child);
    addTearDown(router.dispose);
    await tester.binding.setSurfaceSize(const Size(logicalWidth, logicalHeight));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      TranslationProvider(
        child: MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) =>
                  UserBloc(_FakeUserRepo(), sl())..add(const UserEvent.init()),
            ),
            BlocProvider(create: (_) => ShareCubit(repo)),
            BlocProvider(create: (_) => CopyLinkCubit(repo)),
          ],
          child: RepaintBoundary(
            key: boundaryKey,
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(logicalWidth, logicalHeight),
                padding: EdgeInsets.only(top: 12, bottom: 16),
                devicePixelRatio: 2.0,
              ),
              child: MaterialApp.router(
                debugShowCheckedModeBanner: false,
                locale: const Locale('ko'),
                supportedLocales: AppLocaleUtils.supportedLocales,
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                theme: AppTheme.theme,
                routerConfig: router.config(
                  navigatorObservers: () => [AutoRouteObserver()],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.runAsync(() async {
      final ctx = boundaryKey.currentContext!;
      final providers = <ImageProvider>[
        Assets.images.defaultProfile.provider(),
        for (final cat in NoticeType.categories) cat.image.provider(),
      ];
      for (final provider in providers) {
        await precacheImage(provider, ctx);
      }
    });
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    await tester.runAsync(() async {
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: pixelRatio);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('${outDir.path}/$filename');
      await file.writeAsBytes(byteData!.buffer.asUint8List());
    });
  }

  testWidgets('generate all 12 v5 survey comparison images', (tester) async {
    final notices = fictionalNotices();

    // 1. feed_old & feed_new
    settings.useV5 = false;
    await capture(
      tester,
      'feed_old.png',
      Scaffold(
        body: const FeedPage(),
        bottomNavigationBar: ZiggleNavigationBar(
          selectedIndex: 0,
          obscured: false,
          onDestinationSelected: (_) {},
          onChatbotPressed: () {},
        ),
      ),
    );

    settings.useV5 = true;
    final feedCubitAll = V5FeedCubit(repo)..load(V5List.feed);
    addTearDown(feedCubitAll.close);
    await capture(
      tester,
      'feed_new.png',
      BlocProvider.value(
        value: feedCubitAll,
        child: Scaffold(
          backgroundColor: V5.gray50,
          extendBody: true,
          body: const V5FeedPage(),
          bottomNavigationBar: V5NavigationBar(
            selectedIndex: 0,
            obscured: false,
            forceFlutter: true,
            onDestinationSelected: (_) {},
            onChatbotPressed: () {},
            onWritePressed: () {},
          ),
        ),
      ),
    );

    // 2. category_old & category_new (recruit tab)
    settings.useV5 = false;
    await capture(
      tester,
      'category_old.png',
      Scaffold(
        body: const CategoryPage(),
        bottomNavigationBar: ZiggleNavigationBar(
          selectedIndex: 1,
          obscured: false,
          onDestinationSelected: (_) {},
          onChatbotPressed: () {},
        ),
      ),
    );

    settings.useV5 = true;
    final feedCubitRecruit = V5FeedCubit(repo)..select(NoticeType.recruit);
    addTearDown(feedCubitRecruit.close);
    await capture(
      tester,
      'category_new.png',
      BlocProvider.value(
        value: feedCubitRecruit,
        child: Scaffold(
          backgroundColor: V5.gray50,
          extendBody: true,
          body: const V5FeedPage(),
          bottomNavigationBar: V5NavigationBar(
            selectedIndex: 0,
            obscured: false,
            forceFlutter: true,
            onDestinationSelected: (_) {},
            onChatbotPressed: () {},
            onWritePressed: () {},
          ),
        ),
      ),
    );

    // 3. detail_footer_old & detail_footer_new
    final sampleNotice = notices.first;
    await capture(
      tester,
      'detail_footer_old.png',
      Scaffold(
        backgroundColor: Palette.white,
        body: Padding(
          padding: const EdgeInsets.fromLTRB(18, 220, 18, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '지원 일정과 활동 내용은 위 안내를 참고해 주세요.\n문의 사항은 인포팀 공식 채널로 남겨 주세요.',
                style: TextStyle(
                  fontSize: 16,
                  height: 1.5,
                  color: Palette.black,
                ),
              ),
              const SizedBox(height: 28),
              _ClassicDetailFooter(notice: sampleNotice),
            ],
          ),
        ),
      ),
    );

    await capture(
      tester,
      'detail_footer_new.png',
      BlocProvider(
        create: (_) => NoticeBloc(repo, sl(), initial: sampleNotice),
        child: Scaffold(
          backgroundColor: Colors.white,
          body: Padding(
            padding: const EdgeInsets.fromLTRB(18, 170, 18, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '지원 일정과 활동 내용은 위 안내를 참고해 주세요.\n문의 사항은 인포팀 공식 채널로 남겨 주세요.',
                  style: V5.body18,
                ),
                const SizedBox(height: 16),
                V5DetailActions(notice: sampleNotice),
              ],
            ),
          ),
        ),
      ),
    );

    // 4. compose_old & compose_new (top of editor, no attachments)
    settings.useV5 = false;
    final oldComposeBloc = NoticeWriteBloc(repo, repo)
      ..add(NoticeWriteEvent.replaceDraft(fictionalDraftEntity));
    addTearDown(oldComposeBloc.close);
    await capture(
      tester,
      'compose_old.png',
      BlocProvider.value(
        value: oldComposeBloc,
        child: const NoticeWriteBodyPage(),
      ),
      settle: false,
    );

    settings.useV5 = true;
    final newComposeBloc = NoticeWriteBloc(repo, repo)
      ..add(NoticeWriteEvent.replaceDraft(fictionalDraftEntity));
    addTearDown(newComposeBloc.close);
    await capture(
      tester,
      'compose_new.png',
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: newComposeBloc),
          BlocProvider(create: (_) => AiBloc(repo)),
        ],
        child: const V5ComposePage(),
      ),
      settle: false,
    );

    // 5. options_old & options_new (top of options, no attachments)
    settings.useV5 = false;
    final oldOptionsBloc = NoticeWriteBloc(repo, repo)
      ..add(NoticeWriteEvent.replaceDraft(fictionalDraftEntity));
    addTearDown(oldOptionsBloc.close);
    await capture(
      tester,
      'options_old.png',
      BlocProvider.value(
        value: oldOptionsBloc,
        child: const NoticeWriteConfigPage(),
      ),
    );

    settings.useV5 = true;
    final newOptionsBloc = NoticeWriteBloc(repo, repo)
      ..add(NoticeWriteEvent.replaceDraft(fictionalDraftEntity));
    addTearDown(newOptionsBloc.close);
    await capture(
      tester,
      'options_new.png',
      BlocProvider.value(
        value: newOptionsBloc,
        child: const V5OptionsPage(),
      ),
    );

    // 6. confirm_old & confirm_new (classic consent vs v5 publish confirm sheet with summary + 3 consents)
    settings.useV5 = false;
    final oldConfirmBloc = NoticeWriteBloc(repo, repo)
      ..add(NoticeWriteEvent.replaceDraft(fictionalDraftEntity));
    addTearDown(oldConfirmBloc.close);
    await capture(
      tester,
      'confirm_old.png',
      BlocProvider.value(
        value: oldConfirmBloc,
        child: const NoticeWriteConsentPage(),
      ),
    );

    settings.useV5 = true;
    final newConfirmBloc = NoticeWriteBloc(repo, repo)
      ..add(NoticeWriteEvent.replaceDraft(fictionalDraftEntity));
    addTearDown(newConfirmBloc.close);
    await capture(
      tester,
      'confirm_new.png',
      BlocProvider.value(
        value: newConfirmBloc,
        child: Stack(
          children: [
            const Positioned.fill(child: V5OptionsPage()),
            const Positioned.fill(child: ColoredBox(color: Color(0x66000000))),
            Align(
              alignment: Alignment.bottomCenter,
              child: MediaQuery(
                data: const MediaQueryData(
                  size: Size(logicalWidth, logicalHeight),
                  padding: EdgeInsets.only(bottom: 16),
                  viewPadding: EdgeInsets.only(top: 59, bottom: 16),
                  devicePixelRatio: 2.0,
                ),
                child: Material(
                  color: Colors.white,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: V5PublishConfirmSheet(draft: fictionalDraftEntity),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    // Verify all 12 files exist.
    const expected = [
      'feed_old.png',
      'feed_new.png',
      'category_old.png',
      'category_new.png',
      'detail_footer_old.png',
      'detail_footer_new.png',
      'compose_old.png',
      'compose_new.png',
      'options_old.png',
      'options_new.png',
      'confirm_old.png',
      'confirm_new.png',
    ];
    for (final name in expected) {
      expect(File('${outDir.path}/$name').existsSync(), isTrue);
    }
  });
}

Future<void> _loadRealFonts() async {
  Future<void> loadFamily(String family, List<String> paths) async {
    final loader = FontLoader(family);
    var loaded = 0;
    for (final path in paths) {
      final file = File(path);
      if (file.existsSync()) {
        final bytes = await file.readAsBytes();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
        loaded++;
      }
    }
    if (loaded == 0) {
      throw StateError(
        'Required font family "$family" could not be loaded. '
        'Expected at least one of:\n${paths.map((p) => '  - $p').join('\n')}',
      );
    }
    await loader.load();
  }

  final home = Platform.environment['HOME'] ?? '';
  final pretendardPaths = [
    '$home/Library/Fonts/Pretendard-Regular.otf',
    '$home/Library/Fonts/Pretendard-Medium.otf',
    '$home/Library/Fonts/Pretendard-SemiBold.otf',
    '$home/Library/Fonts/Pretendard-Bold.otf',
  ];
  await loadFamily('Pretendard', pretendardPaths);
  await loadFamily('Roboto', pretendardPaths);
  await loadFamily('FlutterTest', pretendardPaths);
  await loadFamily('Ahem', pretendardPaths);
  await loadFamily('.SF UI Text', pretendardPaths);
  await loadFamily('sans-serif', pretendardPaths);

  await loadFamily(FontFamily.bithumbGothic, [
    'assets/fonts/BithumbGothic/BithumbGothic-Basic.otf',
    'assets/fonts/BithumbGothic/BithumbGothic-Original.otf',
  ]);

  await loadFamily(FontFamily.tossFace, [
    'assets/fonts/TossFace/TossFaceFontWeb.otf',
  ]);

  // Locate Flutter's MaterialIcons font relative to the running dart/flutter SDK.
  final dartDir = File(Platform.resolvedExecutable).parent;
  final flutterCandidates = [
    '${dartDir.path}/../../../artifacts/material_fonts/MaterialIcons-Regular.otf',
    '$home/.asdf/installs/flutter/3.50.0-stable/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ];
  await loadFamily('MaterialIcons', flutterCandidates);
}

class _ClassicDetailFooter extends StatelessWidget {
  const _ClassicDetailFooter({required this.notice});

  final NoticeEntity notice;

  @override
  Widget build(BuildContext context) {
    Widget chip({
      required Widget icon,
      required String text,
      bool selected = false,
      bool isToggle = false,
    }) {
      return ZigglePressable(
        onPressed: () {},
        decoration: BoxDecoration(
          color: selected ? Palette.primary : Palette.grayLight,
          borderRadius: const BorderRadius.all(Radius.circular(10)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              const SizedBox(width: 4),
              Text(
                text,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: selected
                      ? Palette.white
                      : isToggle
                      ? Palette.grayText
                      : Palette.black,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 10,
      children: [
        for (final reaction in NoticeReaction.values)
          chip(
            isToggle: true,
            selected: notice.reacted(reaction),
            icon: reaction.icon(notice.reacted(reaction)),
            text: notice.reactionsBy(reaction).toString(),
          ),
        chip(
          icon: Assets.icons.share.svg(),
          text: context.t.notice.detail.share,
        ),
        chip(
          icon: Assets.icons.link.svg(),
          text: context.t.notice.detail.copy,
        ),
        chip(
          icon: Assets.icons.flag.svg(),
          text: context.t.notice.detail.report,
        ),
        chip(
          icon: Assets.icons.warningTriangle.svg(
            colorFilter: const ColorFilter.mode(Palette.black, BlendMode.srcIn),
          ),
          text: context.t.notice.detail.block,
        ),
      ],
    );
  }
}

class _SinglePageRouter extends RootStackRouter {
  _SinglePageRouter(this.child);

  final Widget child;

  @override
  List<AutoRoute> get routes => [
    AutoRoute(
      path: '/',
      page: PageInfo('SurveyShotRoute', builder: (_) => child),
    ),
  ];
}

class _FakeSettings extends Fake implements HiveSettingRepository {
  @override
  bool useV5 = false;
  @override
  bool v5PromptShown = true;
}

class _FakeUserRepo extends Fake implements UserRepository {
  @override
  Stream<UserEntity?> get me => Stream.value(
    UserEntity(
      uuid: 'mock-user',
      name: '지글학생',
      email: 'student@example.org',
      studentId: '20260000',
      consent: DateTime(2026),
    ),
  );
}

class _FakeRepo extends Fake
    implements
        NoticeRepository,
        AiRepository,
        DraftSaveRepository,
        NoticeShareRepository,
        NoticeCopyLinkRepository {
  _FakeRepo(this._notices, this._draft);

  final List<NoticeEntity> _notices;
  final NoticeWriteDraftModel _draft;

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
    if ((offset ?? 0) > 0) return NoticeListEntity(total: 0, list: const []);
    final byCategory = switch (type) {
      NoticeType.recruit => _notices.where(
        (n) => n.category == NoticeCategory.recruit,
      ),
      _ => _notices,
    };
    final list = byCategory
        .where((n) => authorId == null || n.author.uuid == authorId)
        .toList();
    return NoticeListEntity(total: list.length, list: list);
  }

  @override
  Future<NoticeWriteDraftEntity?> getDraft({int? noticeId}) async =>
      _draft.toEntity();

  @override
  Future<void> saveDraft(NoticeWriteDraftEntity draft, {int? noticeId}) async {}

  @override
  Future<void> deleteDraft({int? noticeId}) async {}
}
