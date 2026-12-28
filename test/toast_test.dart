import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_toast.dart';
import 'package:ziggle/app/modules/core/data/dio/status_code.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';

class _V5Settings extends Fake implements HiveSettingRepository {
  @override
  bool useV5 = true;
}

DioException _dioError(int statusCode) {
  final options = RequestOptions(path: '/');
  return DioException.badResponse(
    statusCode: statusCode,
    requestOptions: options,
    response: Response(requestOptions: options, statusCode: statusCode),
  );
}

void main() {
  Future<void> showToast(WidgetTester tester, Object error) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => context.showToast(
                error.toString(),
                statusCode: error.statusCode,
              ),
              child: const Text('show'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('show'));
    await tester.pump();
  }

  testWidgets('hides a 401 error', (tester) async {
    await showToast(tester, _dioError(401));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('shows a 500 error', (tester) async {
    await showToast(tester, _dioError(500));
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('shows an error without a status code', (tester) async {
    await showToast(tester, Exception('offline'));
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets(
    'v5 mode renders Figma V5Toast pill, supports success/error, hides 401, and auto-dismisses after 2s',
    (tester) async {
      final semantics = tester.ensureSemantics();
      sl.registerSingleton<HiveSettingRepository>(_V5Settings());
      addTearDown(() async {
        V5Toast.dismiss();
        await sl.reset();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  TextButton(
                    onPressed: () => context.showToast(
                      '복사가 완료되었습니다.',
                      type: ToastType.success,
                    ),
                    child: const Text('success'),
                  ),
                  TextButton(
                    onPressed: () => context.showToast(
                      '오류가 발생했어요.',
                      statusCode: 500,
                    ),
                    child: const Text('error'),
                  ),
                  TextButton(
                    onPressed: () => context.showToast('auth', statusCode: 401),
                    child: const Text('unauth'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // 401 is still suppressed in v5.
      await tester.tap(find.text('unauth'));
      await tester.pump();
      expect(find.byType(V5Toast), findsNothing);
      expect(find.byType(SnackBar), findsNothing);

      // Success shows V5Toast pill (not SnackBar) and auto-dismisses after 2s.
      await tester.tap(find.text('success'));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(V5Toast), findsOneWidget);
      expect(tester.widget<V5Toast>(find.byType(V5Toast)).type, ToastType.success);
      expect(find.text('복사가 완료되었습니다.'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('복사가 완료되었습니다.')),
        containsSemantics(label: '복사가 완료되었습니다.', isLiveRegion: true),
      );

      await tester.pump(V5Toast.displayDuration);
      await tester.pumpAndSettle();
      expect(find.byType(V5Toast), findsNothing);

      // Error shows alert V5Toast pill.
      await tester.tap(find.text('error'));
      await tester.pumpAndSettle();
      expect(find.byType(V5Toast), findsOneWidget);
      expect(tester.widget<V5Toast>(find.byType(V5Toast)).type, ToastType.error);
      expect(
        tester.getSemantics(find.bySemanticsLabel('오류가 발생했어요.')),
        containsSemantics(label: '오류가 발생했어요.', isLiveRegion: true),
      );
      semantics.dispose();
    },
  );

  testWidgets('V5Toast can be dismissed or replaced before its first frame', (
    tester,
  ) async {
    addTearDown(V5Toast.dismiss);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('host'))),
    );
    final context = tester.element(find.text('host'));

    V5Toast.show(context, message: 'dismissed');
    V5Toast.dismiss();
    V5Toast.dismiss();
    await tester.pump();
    expect(find.byType(V5Toast), findsNothing);

    V5Toast.show(context, message: 'replaced');
    V5Toast.show(context, message: 'latest');
    await tester.pumpAndSettle();
    expect(find.byType(V5Toast), findsOneWidget);
    expect(find.text('latest'), findsOneWidget);
    expect(find.text('replaced'), findsNothing);
  });

  testWidgets('V5Toast lifts above tab bar inside V5ToastTabBarScope', (
    tester,
  ) async {
    sl.registerSingleton<HiveSettingRepository>(_V5Settings());
    addTearDown(() async {
      V5Toast.dismiss();
      await sl.reset();
    });

    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(393, 852),
            viewPadding: EdgeInsets.only(bottom: 34),
          ),
          child: Scaffold(
            body: Builder(
              builder: (plainCtx) => Column(
                children: [
                  TextButton(
                    onPressed: () => plainCtx.showToast('plain'),
                    child: const Text('plain'),
                  ),
                  V5ToastTabBarScope(
                    child: Builder(
                      builder: (tabCtx) => TextButton(
                        onPressed: () => tabCtx.showToast('tab'),
                        child: const Text('tab'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('plain'));
    await tester.pumpAndSettle();
    final plainBottom = tester.getBottomLeft(find.byType(V5Toast)).dy;

    await tester.tap(find.text('tab'));
    await tester.pumpAndSettle();
    final tabBottom = tester.getBottomLeft(find.byType(V5Toast)).dy;

    // 852 - (34 + 12) = 806; tab bar toast sits significantly higher.
    expect(plainBottom, closeTo(806, 1));
    expect(tabBottom, lessThan(plainBottom - 50));
  });

  testWidgets(
    'v5 mode shows V5Toast above Navigator via rootNavigatorKey and falls back to SnackBar when no Overlay exists',
    (tester) async {
      sl.registerSingleton<HiveSettingRepository>(_V5Settings());
      addTearDown(() async {
        V5Toast.rootNavigatorKey = null;
        V5Toast.dismiss();
        await sl.reset();
      });

      final navKey = GlobalKey<NavigatorState>();
      late BuildContext builderContext;

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navKey,
          builder: (context, child) {
            builderContext = context;
            return child!;
          },
          home: const Scaffold(body: Text('login')),
        ),
      );

      // Without rootNavigatorKey, builderContext has no Overlay -> falls back to SnackBar.
      builderContext.showToast('로그인 실패');
      await tester.pump();
      expect(find.byType(V5Toast), findsNothing);
      expect(find.widgetWithText(SnackBar, '로그인 실패'), findsOneWidget);

      // 401 is still suppressed even via fallback.
      builderContext.showToast('무시', statusCode: 401);
      await tester.pump();
      expect(find.text('무시'), findsNothing);

      // With rootNavigatorKey attached (like App), builderContext shows V5Toast via Navigator overlay.
      V5Toast.rootNavigatorKey = navKey;
      builderContext.showToast('인증 오류');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(V5Toast, '인증 오류'), findsOneWidget);
    },
  );
}
