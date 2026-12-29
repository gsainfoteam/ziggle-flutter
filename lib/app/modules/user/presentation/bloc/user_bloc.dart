import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:injectable/injectable.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/modules/user/domain/repositories/user_repository.dart';

part 'user_bloc.freezed.dart';

@singleton
class UserBloc extends Bloc<UserEvent, UserState> {
  final UserRepository _repository;
  final AnalyticsRepository _analyticsRepository;
  bool _withdrawInProgress = false;

  UserBloc(this._repository, this._analyticsRepository)
    : super(const _Initial()) {
    on<_Init>((event, emit) async {
      return emit.forEach(
        _repository.me,
        onData: (data) {
          switch (data) {
            case SignedOut():
              _analyticsRepository.logChangeUser(null);
              return const _SignedOut();
            case Fetched(:final user):
              _analyticsRepository.logChangeUser(user);
              return _Done(user);
          }
        },
        onError: (_, _) => const _Initial(),
      );
    }, transformer: restartable());
    on<_Fetch>((event, emit) async {
      await _repository.refetchMe();
    });
    on<_Consent>((event, emit) async {
      await _repository.consent();
      await _repository.refetchMe();
    }, transformer: droppable());
    on<_Withdraw>((event, emit) async {
      if (_withdrawInProgress) {
        event.result?.completeError(
          StateError('A withdrawal is already in progress.'),
        );
        return;
      }
      _withdrawInProgress = true;
      try {
        await _repository.withdraw();
        // `initial`로 되돌리면 라우터 가드가 "아직 확인 전"으로 보고 이동을 막는다.
        // 탈퇴는 조회가 끝난 상태이므로 프로필만 비운다.
        emit(const _Done(null));
        event.result?.complete();
      } catch (error, stackTrace) {
        if (event.result case final result?) {
          if (!result.isCompleted) result.completeError(error, stackTrace);
        } else {
          rethrow;
        }
      } finally {
        _withdrawInProgress = false;
      }
    });
  }

  static UserEntity? userOrNull(BuildContext context) =>
      context.read<UserBloc>().state.user;
}

@freezed
sealed class UserEvent with _$UserEvent {
  const factory UserEvent.init() = _Init;
  const factory UserEvent.fetch() = _Fetch;
  const factory UserEvent.consent() = _Consent;
  const factory UserEvent.withdraw({Completer<void>? result}) = _Withdraw;
}

@freezed
sealed class UserState with _$UserState {
  const UserState._();

  const factory UserState.initial() = _Initial;

  /// 로그아웃했다. 다시 로그인하면 프로필을 조회할 때까지 이 상태로 남는다.
  const factory UserState.signedOut() = _SignedOut;

  /// 로그인한 상태에서 받은 프로필. 조회에 실패했거나 탈퇴했으면 `null`이다.
  const factory UserState.done(UserEntity? user) = _Done;

  /// 지금 로그인한 세션의 프로필 조회 결과를 받았는지.
  ///
  /// `signedOut`은 포함하지 않는다. 로그인 직후에는 프로필을 조회하는 동안
  /// `signedOut`이 남아 있는데, 이것을 조회 결과로 보면 라우터 가드가
  /// 동의한 유저에게도 동의 화면을 띄운다. (#747)
  bool get isLoaded => this is _Done;
  UserEntity? get user => mapOrNull(done: (e) => e.user);
  bool get isConsent => user?.hasConsented ?? false;
}
