import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/core/data/repositories/mock_analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/data/models/author_model.dart';
import 'package:ziggle/app/modules/notices/data/models/notice_model.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_list_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_category.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_page.dart';
import 'package:ziggle/gen/strings.g.dart';

class _Repo extends Fake implements NoticeRepository {
  late NoticeEntity notice;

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
}

void main() {
  late _Repo repo;
  late List<String> haptics;

  setUpAll(() async {
    await LocaleSettings.setLocale(AppLocale.ko);
    LocaleSettings.setPluralResolver(
      locale: AppLocale.ko,
      cardinalResolver: (n, {few, many, one, other, two, zero}) =>
          other ?? '$n',
    );
  });

  setUp(() async {
    haptics = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add('${call.arguments}');
          }
          return null;
        });
    sl.registerSingleton<AnalyticsRepository>(MockAnalyticsRepository());
    repo = _Repo()
      ..notice = NoticeModel(
        id: 1,
        views: 1,
        createdAt: DateTime.now(),
        title: '안내',
        content: '<p>본문</p>',
        reactions: const [],
        author: const AuthorModel(name: '인포팀', uuid: 'author'),
        category: NoticeCategory.etc,
        publishedAt: DateTime.now(),
      );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    await sl.reset();
  });

  testWidgets('category tab switch triggers selectionClick only when changing tab', (
    tester,
  ) async {
    final cubit = V5FeedCubit(repo);
    addTearDown(cubit.close);
    await cubit.load(V5List.feed);
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: Scaffold(
            body: BlocProvider.value(value: cubit, child: const V5FeedPage()),
          ),
        ),
      ),
    );

    await tester.tap(find.text('전체'));
    await tester.pump();
    expect(haptics, isEmpty);

    await tester.tap(find.text('모집'));
    await tester.pumpAndSettle();
    expect(haptics, ['HapticFeedbackType.selectionClick']);
  });
}
