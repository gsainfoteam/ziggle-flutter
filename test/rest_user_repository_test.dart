import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ziggle/app/modules/auth/domain/repositories/auth_repository.dart';
import 'package:ziggle/app/modules/user/data/data_sources/remote/user_api.dart';
import 'package:ziggle/app/modules/user/data/models/user_model.dart';
import 'package:ziggle/app/modules/user/data/repositories/rest_user_repository.dart';
import 'package:ziggle/app/modules/user/domain/repositories/user_repository.dart';

class _AuthRepository implements AuthRepository {
  final signedIn = StreamController<bool>();
  @override
  Stream<bool> get isSignedIn => signedIn.stream;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Each `info` call waits until the test answers it.
class _UserApi implements UserApi {
  final requests = <Completer<UserModel>>[];
  @override
  Future<UserModel> info() {
    final request = Completer<UserModel>();
    requests.add(request);
    return request.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

UserModel _user(String uuid) => UserModel(
  email: '$uuid@example.invalid',
  name: uuid,
  uuid: uuid,
  consent: DateTime(2026),
);

void main() {
  late _AuthRepository auth;
  late _UserApi api;
  late RestUserRepository repository;
  late List<MeResult> results;

  setUp(() {
    auth = _AuthRepository();
    api = _UserApi();
    repository = RestUserRepository(api, auth);
    results = [];
    repository.me.listen(results.add);
  });
  tearDown(() => auth.signedIn.close());

  String describe(MeResult result) => switch (result) {
    SignedOut() => 'signed out',
    Fetched(:final user) => 'fetched ${user?.uuid}',
  };

  test('sign-in reports nothing until the profile arrives', () async {
    auth.signedIn.add(false);
    await pumpEventQueue();
    auth.signedIn.add(true);
    await pumpEventQueue();
    expect(results.map(describe), ['signed out']);

    api.requests.single.complete(_user('a'));
    await pumpEventQueue();
    expect(results.map(describe), ['signed out', 'fetched a']);
  });

  test('a profile from an earlier sign-in is dropped', () async {
    auth.signedIn.add(true);
    await pumpEventQueue();
    auth.signedIn.add(false);
    await pumpEventQueue();
    auth.signedIn.add(true);
    await pumpEventQueue();

    api.requests.first.complete(_user('old'));
    await pumpEventQueue();
    expect(results.map(describe), ['signed out']);

    api.requests.last.complete(_user('new'));
    await pumpEventQueue();
    expect(results.map(describe), ['signed out', 'fetched new']);
  });

  test('a failed lookup is still a result for the signed-in user', () async {
    auth.signedIn.add(true);
    await pumpEventQueue();
    api.requests.single.completeError(Exception('offline'));
    await pumpEventQueue();
    expect(results.map(describe), ['fetched null']);
  });
}
