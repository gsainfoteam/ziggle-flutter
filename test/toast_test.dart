import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';

String _dioError(int statusCode) {
  final options = RequestOptions(path: '/');
  return DioException.badResponse(
    statusCode: statusCode,
    requestOptions: options,
    response: Response(requestOptions: options, statusCode: statusCode),
  ).toString();
}

void main() {
  Future<void> showToast(WidgetTester tester, String message) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => context.showToast(message),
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
}
