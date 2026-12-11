import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/modules/auth/domain/repositories/auth_repository.dart';
import 'package:ziggle/app/modules/core/data/repositories/mock_analytics_repository.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/auth_bloc.dart';

class _FailingLoginRepository implements AuthRepository {
  @override
  Stream<bool> get isSignedIn => const Stream.empty();
  @override
  Future<void> login() {
    final options = RequestOptions(path: 'login');
    throw DioException.badResponse(
      statusCode: 401,
      requestOptions: options,
      response: Response(requestOptions: options, statusCode: 401),
    );
  }

  @override
  Future<void> logout() async {}
}

void main() {
  test('a 401 from login still shows a toast', () async {
    final bloc = AuthBloc(_FailingLoginRepository(), MockAnalyticsRepository());
    bloc.add(const AuthEvent.login(source: PageSource.profile));
    final error = await bloc.stream.firstWhere((state) => state.hasError);
    expect(
      error.whenOrNull(error: (message, statusCode) => statusCode),
      isNull,
    );
    await bloc.close();
  });

  test('a second login while signed in keeps the session', () async {
    final repository = _SignedInRepository();
    final bloc = AuthBloc(repository, MockAnalyticsRepository())
      ..add(const AuthEvent.load());
    await bloc.stream.firstWhere((state) => state.hasUser);

    // #747: the login page stays up while the profile is on its way.
    bloc.add(const AuthEvent.login(source: PageSource.login));
    await pumpEventQueue();
    expect(bloc.state.hasUser, isTrue);
    expect(repository.logins, 0);
    await bloc.close();
  });
}

class _SignedInRepository implements AuthRepository {
  var logins = 0;
  @override
  Stream<bool> get isSignedIn => Stream.value(true);
  @override
  Future<void> login() async => logins++;
  @override
  Future<void> logout() async {}
}
