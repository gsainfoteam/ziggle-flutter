import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:injectable/injectable.dart';
import 'package:ziggle/app/modules/core/data/dio/status_code.dart';
import 'package:ziggle/app/modules/core/domain/repositories/messaging_repository.dart';

part 'messaging_bloc.freezed.dart';

@injectable
class MessagingBloc extends Bloc<MessagingEvent, MessagingState> {
  final MessagingRepository _repository;

  MessagingBloc(this._repository) : super(const _Initial()) {
    on<_Init>((event, emit) async {
      emit(const _Loading());
      try {
        await _repository.init();
        emit(const _Loaded());
      } catch (e) {
        emit(_Error(e.toString(), statusCode: e.statusCode));
      }
    });
    on<_Refresh>((event, emit) async {
      emit(const _Loading());
      try {
        await _repository.refresh();
      } catch (e) {
        emit(_Error(e.toString(), statusCode: e.statusCode));
      }
      emit(const _Loaded());
    });
  }
}

@freezed
sealed class MessagingEvent with _$MessagingEvent {
  const factory MessagingEvent.init() = _Init;
  const factory MessagingEvent.refresh() = _Refresh;
}

@freezed
sealed class MessagingState with _$MessagingState {
  const factory MessagingState.initial() = _Initial;
  const factory MessagingState.loading() = _Loading;
  const factory MessagingState.loaded() = _Loaded;
  const factory MessagingState.error(String message, {int? statusCode}) =
      _Error;
}
