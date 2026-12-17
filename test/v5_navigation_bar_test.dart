import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_navigation_bar.dart';
import 'package:ziggle/gen/strings.g.dart';

const _channel = MethodChannel('ziggle/native_tab_bar');

/// Records what the bar asks of the app.
class _Calls {
  final pages = <int>[];
  var chatbot = 0;
  var write = 0;
}

Widget _bar(
  _Calls calls, {
  Key? key,
  int selected = 0,
  bool obscured = false,
}) => V5NavigationBar(
  key: key,
  selectedIndex: selected,
  onDestinationSelected: calls.pages.add,
  onChatbotPressed: () => calls.chatbot++,
  onWritePressed: () => calls.write++,
  obscured: obscured,
);

Widget _app(Widget bar) => TranslationProvider(
  child: MaterialApp(home: Scaffold(bottomNavigationBar: bar)),
);

void main() {
  tearDown(() {
    V5NavigationBar.debugIsNative = null;
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  group('Flutter bar', () {
    setUp(() => V5NavigationBar.debugIsNative = false);

    testWidgets('pages select by their shell index, actions never select', (
      tester,
    ) async {
      final calls = _Calls();
      await tester.pumpWidget(_app(_bar(calls)));

      await tester.tap(find.text('Bookmarks'));
      await tester.tap(find.text('Profile'));
      await tester.tap(find.text('Home'));
      await tester.tap(find.text('Chatbot'));
      await tester.tap(find.text('Write'));
      await tester.pumpAndSettle();

      expect(calls.pages, [1, 2, 0]);
      expect(calls.chatbot, 1);
      expect(calls.write, 1);
    });

    testWidgets('marks only the selected page as selected', (tester) async {
      final calls = _Calls();
      await tester.pumpWidget(_app(_bar(calls, selected: 2)));

      bool? selected(String label) => tester
          .getSemantics(find.text(label))
          .getSemanticsData()
          .flagsCollection
          .isSelected
          .toBoolOrNull();

      expect(selected('Profile'), isTrue);
      expect(selected('Home'), isFalse);
      expect(selected('Bookmarks'), isFalse);
      expect(selected('Chatbot'), isNull);
      expect(selected('Write'), isNull);
    });

    group('in Korean', () {
      setUp(() => LocaleSettings.setLocale(AppLocale.ko));

      testWidgets('uses the design labels', (tester) async {
        await tester.pumpWidget(_app(_bar(_Calls())));

        for (final label in ['홈', '북마크', '챗봇', '작성', '내 정보']) {
          expect(find.text(label), findsOneWidget);
        }
      });
    });
  });

  group('iOS 26 native bar', () {
    late List<MethodCall> sent;

    setUp(() {
      V5NavigationBar.debugIsNative = true;
      sent = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
            sent.add(call);
            return call.method == 'update' ? 90.0 : null;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, null);
    });

    Map<Object?, Object?> lastUpdate() =>
        sent.lastWhere((call) => call.method == 'update').arguments as Map;

    Future<void> tapNative(WidgetTester tester, int index) =>
        tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          _channel.name,
          _channel.codec.encodeMethodCall(
            MethodCall('valueChanged', {'index': index}),
          ),
          (_) {},
        );

    testWidgets('sends five template-image items with chatbot and write as '
        'actions, and no separate chatbot button', (tester) async {
      await tester.pumpWidget(_app(_bar(_Calls(), selected: 2)));
      await tester.pump();

      final update = lastUpdate();
      final items = (update['items'] as List).cast<Map>();
      expect(items.map((item) => item['label']), [
        'Home',
        'Bookmarks',
        'Chatbot',
        'Write',
        'Profile',
      ]);
      expect(items.map((item) => item['icon']), [
        'V5TabHome',
        'V5TabBookmark',
        'V5TabChat',
        'V5TabWrite',
        'V5TabProfile',
      ]);
      expect(items.map((item) => item['selectedIcon']), [
        'V5TabHomeFilled',
        'V5TabBookmarkFilled',
        'V5TabChat',
        'V5TabWrite',
        'V5TabProfile',
      ]);
      expect(items.every((item) => item['isAsset'] == true), isTrue);
      expect(items.map((item) => item['isAction']), [
        false,
        false,
        true,
        true,
        false,
      ]);
      // Profile, the third page, is the fifth item.
      expect(update['selectedIndex'], 4);
      expect(update['chatbotLabel'], isNull);
    });

    testWidgets('uses light glass even with a dark system appearance', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          MediaQuery(
            data: const MediaQueryData(platformBrightness: Brightness.dark),
            child: _bar(_Calls()),
          ),
        ),
      );
      await tester.pump();
      expect(lastUpdate()['isDark'], isFalse);
    });

    testWidgets('maps native taps back to pages and actions', (tester) async {
      final calls = _Calls();
      await tester.pumpWidget(_app(_bar(calls)));
      await tester.pump();

      for (final index in [1, 2, 3, 4, 0]) {
        await tapNative(tester, index);
      }

      expect(calls.pages, [1, 2, 0]);
      expect(calls.chatbot, 1);
      expect(calls.write, 1);
    });

    testWidgets('a router reset hands the native bar to the new shell', (
      tester,
    ) async {
      final old = _Calls();
      final fresh = _Calls();

      await tester.pumpWidget(_app(_bar(old, key: const ValueKey('old'))));
      await tester.pump();
      // During the reset the new shell mounts while the old one is still
      // around, and the old one rebuilds as it gets covered.
      await tester.pumpWidget(
        _app(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _bar(old, key: const ValueKey('old'), obscured: true),
              _bar(fresh, key: const ValueKey('new'), selected: 1),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.pumpWidget(
        _app(_bar(fresh, key: const ValueKey('new'), selected: 1)),
      );
      await tester.pump();

      expect(sent.map((call) => call.method), isNot(contains('dispose')));
      expect(lastUpdate()['obscured'], isFalse);
      expect(lastUpdate()['selectedIndex'], 1);

      await tapNative(tester, 2);
      expect(fresh.chatbot, 1);
      expect(old.chatbot, 0);

      await tester.pumpWidget(const SizedBox());
      expect(sent.last.method, 'dispose');
    });
  });
}
