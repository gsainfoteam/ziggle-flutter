import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';

abstract class UserRepository {
  Future<UserEntity?> refetchMe();
  Stream<MeResult> get me;
  Future<void> consent();
  Future<void> withdraw();
}

/// [UserRepository.me]가 내보내는 값.
///
/// 로그아웃과 프로필 조회 결과를 구분한다. 둘 다 `null`로 내보내면, 로그인
/// 직후 프로필을 조회하는 동안 라우터 가드가 로그아웃 때 받은 `null`을
/// 미동의로 보고 동의 화면을 띄운다. (#747)
sealed class MeResult {
  const MeResult();
}

/// 로그인하지 않았다.
final class SignedOut extends MeResult {
  const SignedOut();
}

/// 로그인한 상태에서 프로필을 조회했다.
final class Fetched extends MeResult {
  const Fetched(this.user);

  /// 조회에 실패하면 `null`이다. 미동의 유저는 `consent`가 없는 프로필이다.
  final UserEntity? user;
}
