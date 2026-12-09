import 'dart:async';

import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:rxdart/rxdart.dart';
import 'package:ziggle/app/modules/auth/domain/repositories/auth_repository.dart';
import 'package:ziggle/app/modules/user/data/data_sources/remote/user_api.dart';
import 'package:ziggle/app/modules/user/data/models/user_model.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/modules/user/domain/repositories/user_repository.dart';

@Singleton(as: UserRepository, dispose: RestUserRepository.dispose)
class RestUserRepository implements UserRepository {
  final UserApi _api;
  final AuthRepository _authRepository;
  final _subject = BehaviorSubject<MeResult>();

  static void dispose(UserRepository inst) {
    final instance = inst as RestUserRepository;
    instance._subject.close();
  }

  RestUserRepository(this._api, this._authRepository) {
    // 로그인 상태가 바뀌면 진행 중이던 조회 결과는 버린다. 이전 세션의 조회가
    // 늦게 끝나서 지금 세션의 결과처럼 보이면 안 된다.
    _authRepository.isSignedIn
        .switchMap(
          (signedIn) => signedIn
              ? Stream.fromFuture(_fetch())
              : Stream.value(const SignedOut()),
        )
        .listen(_subject.add);
  }

  /// 어떤 에러가 나든 결과를 돌려줘야 UserBloc이 initial에 갇히지 않는다.
  Future<MeResult> _fetch() async {
    try {
      return Fetched(await _api.info());
    } catch (e) {
      // consent가 없다는 에러만 미동의 유저로 바꾼다.
      if (_isConsentRequired(e)) {
        const noConsent = UserModel(
          email: 'noconsent',
          name: 'noconsent',
          uuid: 'noconsent',
        );
        return const Fetched(noConsent);
      }
      return const Fetched(null);
    }
  }

  /// 응답 body가 Map이 아니거나 비어 있을 수 있으므로 방어적으로 확인한다.
  /// consent 이슈로 넘어가지 않는 문제를 해결하기 위해 기존 코드에서 Consent required 문구에 대한 예외를 적용
  static bool _isConsentRequired(Object error) {
    if (error is! DioException) return false;
    final data = error.response?.data;
    if (data is! Map) return false;
    return data['message'] == 'Consent required';
  }

  @override
  Stream<MeResult> get me => _subject.stream;

  @override
  Future<UserEntity?> refetchMe() async {
    try {
      final user = await _api.info();
      _subject.add(Fetched(user));
      return user;
    } catch (_) {
      _subject.add(const Fetched(null));
      return null;
    }
  }

  @override
  Future<void> consent() async {
    await _api.consent();
  }

  @override
  Future<void> withdraw() async {
    await _api.withdraw();
  }
}
