import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:injectable/injectable.dart';
import 'package:ziggle/app/modules/auth/domain/repositories/auth_repository.dart';
import 'package:ziggle/app/modules/core/data/dio/status_code.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/event_type.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';

part 'auth_bloc.freezed.dart';

@singleton
class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final AuthRepository _repository;
  final AnalyticsRepository _analyticsRepository;

  AuthBloc(this._repository, this._analyticsRepository)
    : super(const AuthState.initial()) {
    on<_Load>((event, emit) async {
      emit(const _Loading());
      return emit.forEach(
        _repository.isSignedIn,
        onData: (v) => v ? const _Authenticated() : const _Unauthenticated(),
        onError: (error, stackTrace) =>
            _Error(error.toString(), statusCode: error.statusCode),
      );
    }, transformer: restartable());
    on<_Login>((event, emit) async {
      // 이미 로그인했으면 무시한다. 다시 로그인해도 `isSignedIn`은 같은 값을
      // 내보내지 않으므로, loading에서 돌아오지 못한다. (#747)
      if (state.hasUser) return;
      emit(const _Loading());
      try {
        await _repository.login();
        _analyticsRepository.logEvent(
          EventType.action,
          AnalyticsEvent.profileLogin(event.source),
        );
      } catch (e) {
        emit(_Error(e.toString()));
      }
    }, transformer: droppable());
    on<_Logout>((event, emit) async {
      emit(const _Loading());
      try {
        await _repository.logout();
        _analyticsRepository.logEvent(
          EventType.action,
          AnalyticsEvent.profileLogout(event.source),
        );
      } on Exception catch (e) {
        emit(_Error(e.toString(), statusCode: e.statusCode));
      } finally {
        emit(const _Unauthenticated());
      }
    }, transformer: droppable());
  }

  static bool hasUser(BuildContext context) =>
      context.read<AuthBloc>().state.hasUser;
}

@freezed
sealed class AuthEvent with _$AuthEvent {
  const factory AuthEvent.load() = _Load;
  const factory AuthEvent.login({required PageSource source}) = _Login;
  const factory AuthEvent.logout({required PageSource source}) = _Logout;
}

@freezed
sealed class AuthState with _$AuthState {
  const AuthState._();
  const factory AuthState.initial() = _Initial;
  const factory AuthState.loading() = _Loading;
  const factory AuthState.unauthenticated() = _Unauthenticated;
  const factory AuthState.authenticated() = _Authenticated;
  const factory AuthState.error(String message, {int? statusCode}) = _Error;

  bool get hasUser => this is _Authenticated;
  bool get isLoading => this is _Loading || this is _Initial;
  bool get hasError => this is _Error;
}
