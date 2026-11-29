import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/core/data/dio/status_code.dart';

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
}
