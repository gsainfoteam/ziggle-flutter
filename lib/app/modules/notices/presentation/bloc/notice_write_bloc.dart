import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:injectable/injectable.dart';
import 'package:ziggle/app/modules/core/data/dio/status_code.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_group_entity.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_write_draft_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/draft_save_repository.dart';
import 'package:ziggle/app/modules/notices/domain/repositories/notice_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_cubit.dart';

part 'notice_write_bloc.freezed.dart';

@injectable
class NoticeWriteBloc extends Bloc<NoticeWriteEvent, NoticeWriteState> {
  final NoticeRepository _repository;
  final DraftSaveRepository _draftSaveRepository;
  _EditProgress? _editProgress;
  ({NoticeEntity notice, NoticeWriteDraftEntity korean})? _created;

  NoticeWriteBloc(this._repository, this._draftSaveRepository)
    : super(const _Initial()) {
    on<_Init>((event, emit) async {
      _editProgress = null;
      _created = null;
      try {
        final draft = await _draftSaveRepository.getDraft();
        emit(_Draft(draft ?? NoticeWriteDraftEntity()));
      } catch (e) {
        await _draftSaveRepository.deleteDraft().catchError((_) {});
        emit(
          _Error(
            NoticeWriteDraftEntity(),
            e.toString(),
            statusCode: e.statusCode,
          ),
        );
        emit(_Draft());
      }
    });
    // Keep localized titles and bodies together when a translation is removed.
    on<_ReplaceDraft>((event, emit) => emit(_Draft(event.draft)));
    on<_SetTitle>(
      (event, emit) => emit(
        _Draft(
          state.draft.copyWith(
            titles: {...state.draft.titles, event.lang: event.title},
          ),
        ),
      ),
    );
    on<_SetBody>(
      (event, emit) => emit(
        _Draft(
          state.draft.copyWith(
            bodies: {...state.draft.bodies, event.lang: event.body},
          ),
        ),
      ),
    );
    on<_SetImages>(
      (event, emit) => emit(_Draft(state.draft.copyWith(images: event.images))),
    );
    on<_SetConfig>(
      (event, emit) => emit(
        _Draft(
          state.draft.copyWith(
            type: event.type,
            tags: event.tags,
            deadline: event.deadline,
            group: event.group,
          ),
        ),
      ),
    );
    on<_AddAdditional>(
      (event, emit) => emit(
        _Draft(
          state.draft.copyWith(
            deadline: event.deadline,
            additionalContent: event.contents,
          ),
        ),
      ),
    );
    on<_Publish>((event, emit) async {
      if (state.isLoading) return;
      final draft = state.draft;
      try {
        emit(_Loading(draft));

        if (event.prevNotice != null) {
          final notice = await _publishEdit(event.prevNotice!, draft);
          V5FeedCubit.notifyUpdated(notice);
          emit(_Done(draft, notice));
        } else {
          final korean = _koreanPart(draft);
          // A partly published notice can't take every edit, so replace it.
          if (_created case final created? when created.korean != korean) {
            await _repository.deleteNotice(created.notice.id);
            _created = null;
          }
          final created = _created ??= (
            notice: await _repository.write(
              title: draft.titles[Language.ko]!,
              content: draft.bodies[Language.ko]!,
              type: draft.type!,
              tags: draft.tags,
              images: draft.images,
              deadline: draft.deadline,
              group: draft.group,
            ),
            korean: korean,
          );
          final notice = created.notice;
          if (draft.bodies.containsKey(Language.en)) {
            await _repository.writeForeign(
              id: notice.id,
              title: draft.titles[Language.en],
              content: draft.bodies[Language.en]!,
              contentId: 1,
              lang: Language.en,
              deadline: draft.deadline,
            );
          }
          _created = null;
          await _draftSaveRepository.deleteDraft().catchError((_) {});
          emit(_Done(draft, notice));
        }
      } catch (e) {
        emit(_Error(draft, e.toString(), statusCode: e.statusCode));
      }
    });
    on<_Save>((event, emit) async {
      final draft = state.draft;
      emit(_Loading(draft));
      try {
        await _draftSaveRepository.saveDraft(draft);
        emit(_Saved(draft));
      } catch (e) {
        emit(_Error(draft, e.toString(), statusCode: e.statusCode));
      }
    });
  }

  static NoticeWriteDraftEntity _koreanPart(NoticeWriteDraftEntity draft) =>
      draft.copyWith(
        titles: {Language.ko: draft.titles[Language.ko]!},
        bodies: {Language.ko: draft.bodies[Language.ko]!},
        aiTranslated: false,
      );

  Future<NoticeEntity> _publishEdit(
    NoticeEntity previous,
    NoticeWriteDraftEntity draft,
  ) async {
    final id = previous.id;
    final retry = _editProgress?.noticeId == id;
    final progress = retry
        ? _editProgress!
        : (_editProgress = _EditProgress(id));
    // Refresh inside the write flow so a failed refresh leaves the draft retryable.
    final notice = retry
        ? await _repository.getNotice(id, getAllLanguages: true)
        : previous;

    final korean = draft.bodies[Language.ko];
    if (!notice.isPublished && korean != null && korean != progress.korean) {
      await _repository.modify(
        id: id,
        content: korean,
        deadline: notice.deadline ?? notice.currentDeadline,
      );
      progress.korean = korean;
    }

    final english = draft.bodies[Language.en];
    if (english != null &&
        !progress.englishAdded &&
        !notice.langs.contains(Language.en) &&
        !notice.contents.containsKey(Language.en)) {
      await _repository.writeForeign(
        id: id,
        deadline: notice.deadline,
        title: draft.titles[Language.en]!,
        content: english,
        contentId: 1,
        lang: Language.en,
      );
      progress.englishAdded = true;
    }

    if (draft.additionalContent[Language.ko] case final additional?) {
      final change = (content: additional, deadline: draft.deadline);
      var saved = progress.additional;
      if (saved == null || saved.change != change) {
        final deadline = draft.deadline ?? notice.currentDeadline;
        final added = await _repository.addAdditionalContent(
          id: id,
          content: additional,
          deadline: deadline,
        );
        saved = (change: change, id: added.lastContentId, deadline: deadline);
        progress.additional = saved;
        progress.additionalEnglishAdded = false;
      }

      final contentId = saved.id;
      final english = draft.additionalContent[Language.en];
      if (english != null &&
          !progress.additionalEnglishAdded &&
          !notice.additionalContents.any(
            (entry) => entry.id == contentId && entry.lang == Language.en,
          )) {
        await _repository.writeForeign(
          id: id,
          contentId: contentId,
          content: english,
          deadline: saved.deadline,
          lang: Language.en,
        );
        progress.additionalEnglishAdded = true;
      }
    }

    final noticeAfterEdit = await _repository.getNotice(id);
    _editProgress = null;
    return noticeAfterEdit;
  }
}

class _EditProgress {
  _EditProgress(this.noticeId);

  final int noticeId;
  String? korean;
  bool englishAdded = false;
  ({({String content, DateTime? deadline}) change, int id, DateTime? deadline})?
  additional;
  bool additionalEnglishAdded = false;
}

@freezed
class NoticeWriteEvent with _$NoticeWriteEvent {
  const factory NoticeWriteEvent.init() = _Init;
  const factory NoticeWriteEvent.replaceDraft(NoticeWriteDraftEntity draft) =
      _ReplaceDraft;
  const factory NoticeWriteEvent.setTitle(
    String title, [
    @Default(Language.ko) Language lang,
  ]) = _SetTitle;
  const factory NoticeWriteEvent.setBody(
    String body, [
    @Default(Language.ko) Language lang,
  ]) = _SetBody;
  const factory NoticeWriteEvent.setImages(List<File> images) = _SetImages;
  const factory NoticeWriteEvent.setConfig({
    required NoticeType type,
    required List<String> tags,
    DateTime? deadline,
    NoticeGroupEntity? group,
  }) = _SetConfig;
  const factory NoticeWriteEvent.addAdditional({
    DateTime? deadline,
    required Map<Language, String> contents,
  }) = _AddAdditional;
  const factory NoticeWriteEvent.publish([NoticeEntity? prevNotice]) = _Publish;
  const factory NoticeWriteEvent.save() = _Save;
}

@freezed
sealed class NoticeWriteState with _$NoticeWriteState {
  const NoticeWriteState._();
  const factory NoticeWriteState.initial([
    @Default(NoticeWriteDraftEntity()) NoticeWriteDraftEntity draft,
  ]) = _Initial;
  const factory NoticeWriteState.draft([
    @Default(NoticeWriteDraftEntity()) NoticeWriteDraftEntity draft,
  ]) = _Draft;
  const factory NoticeWriteState.loading(NoticeWriteDraftEntity draft) =
      _Loading;
  const factory NoticeWriteState.done(
    NoticeWriteDraftEntity draft,
    NoticeEntity notice,
  ) = _Done;
  const factory NoticeWriteState.saved(NoticeWriteDraftEntity draft) = _Saved;
  const factory NoticeWriteState.error(
    NoticeWriteDraftEntity draft,
    String error, {
    int? statusCode,
  }) = _Error;

  bool get isReady => this is! _Initial;
  bool get hasResult => this is _Done || this is _Error || this is _Saved;
  bool get isLoading => this is _Loading;
  bool get hasChanging =>
      draft.bodies.isNotEmpty || draft.additionalContent.isNotEmpty;
}
