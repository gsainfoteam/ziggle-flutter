import 'dart:io';

import 'package:collection/collection.dart';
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
import 'package:ziggle/gen/strings.g.dart';

part 'notice_write_bloc.freezed.dart';

@injectable
class NoticeWriteBloc extends Bloc<NoticeWriteEvent, NoticeWriteState> {
  final NoticeRepository _repository;
  final DraftSaveRepository _draftSaveRepository;

  /// The notice as it was before the first attempt to publish the current edit,
  /// kept until an attempt succeeds. Anything the server has beyond it was
  /// posted by an earlier attempt.
  NoticeEntity? _editBase;

  NoticeWriteBloc(this._repository, this._draftSaveRepository)
    : super(const _Initial()) {
    on<_Init>((event, emit) async {
      _editBase = null;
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
          final result = await _publishEdit(event.prevNotice!, draft);
          emit(_Done(draft, result.notice, issue: result.issue));
        } else {
          final notice = await _repository.write(
            title: draft.titles[Language.ko]!,
            content: draft.bodies[Language.ko]!,
            type: draft.type!,
            tags: draft.tags,
            images: draft.images,
            deadline: draft.deadline,
            group: draft.group,
          );
          // The notice is public now. Whatever happens next, the draft must not
          // be published a second time.
          await _draftSaveRepository.deleteDraft().catchError((_) {});
          NoticePublishIssue? issue;
          if (draft.bodies.containsKey(Language.en)) {
            try {
              await _repository.writeForeign(
                id: notice.id,
                title: draft.titles[Language.en],
                content: draft.bodies[Language.en]!,
                contentId: 1,
                lang: Language.en,
                deadline: draft.deadline,
              );
            } catch (_) {
              issue = NoticePublishIssue.englishMissing;
            }
          }
          emit(_Done(draft, notice, issue: issue));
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

  /// Posts what [draft] adds to [previous].
  ///
  /// An edit takes several requests and any of them can fail. A retry reads the
  /// notice again and sends only what the server does not have yet.
  Future<({NoticeEntity notice, NoticePublishIssue? issue})> _publishEdit(
    NoticeEntity previous,
    NoticeWriteDraftEntity draft,
  ) async {
    final id = previous.id;
    final retrying = _editBase != null;
    final base = _editBase ??= previous;
    final notice = retrying
        ? await _repository.getNotice(id, getAllLanguages: true)
        : previous;
    final currentDeadline = notice.currentDeadline ?? notice.deadline;
    var keptPosted = false;

    final korean = draft.bodies[Language.ko];
    if (!notice.isPublished &&
        korean != null &&
        korean != notice.contents[Language.ko]) {
      await _repository.modify(
        id: id,
        content: korean,
        deadline: currentDeadline,
      );
    }

    final english = draft.bodies[Language.en];
    if (english != null && !base.hasEnglish) {
      if (!notice.hasEnglish) {
        await _repository.writeForeign(
          id: id,
          deadline: notice.deadline,
          title: draft.titles[Language.en]!,
          content: english,
          contentId: 1,
          lang: Language.en,
        );
      } else {
        // The server has no way to change a title that is already posted.
        keptPosted = draft.titles[Language.en] != notice.titles[Language.en];
        if (english != notice.contents[Language.en]) {
          try {
            await _repository.modify(
              id: id,
              content: english,
              deadline: currentDeadline,
              lang: Language.en,
            );
          } catch (e) {
            // The server refuses edits a while after the notice was created.
            if (e.statusCode != 403) rethrow;
            keptPosted = true;
          }
        }
      }
    }

    if (draft.additionalContent[Language.ko] case final additional?) {
      final posted = notice.additionalContents.where(
        (entry) => entry.id > base.lastContentId && entry.content.isNotEmpty,
      );
      final postedKorean = posted
          .where((entry) => entry.lang == Language.ko)
          .lastOrNull;
      final english = draft.additionalContent[Language.en] ?? '';
      // When Edit is reopened after a partial publish (Korean posted, English
      // missing), reuse the matching posted Korean addition so English attaches
      // to it instead of posting a duplicate Korean addition.
      final existingUnmatchedKorean =
          postedKorean == null &&
              additional.trim().isNotEmpty &&
              english.isNotEmpty
          ? notice.additionalContents.lastWhereOrNull(
              (entry) =>
                  entry.lang == Language.ko &&
                  entry.content.trim() == additional.trim() &&
                  !notice.additionalContents.any(
                    (other) =>
                        other.id == entry.id &&
                        other.lang == Language.en &&
                        other.content.isNotEmpty,
                  ),
            )
          : null;
      final matchedKorean = postedKorean ?? existingUnmatchedKorean;
      // Posted additions can't be changed, so a revised text is not sent again.
      final unsent = matchedKorean == null ? additional : '';
      final koreanMismatch =
          postedKorean != null && postedKorean.content != additional;
      if (koreanMismatch) {
        keptPosted = true;
      }
      final postedEnglish = postedKorean == null
          ? null
          : posted.firstWhereOrNull(
              (entry) =>
                  entry.id == postedKorean.id && entry.lang == Language.en,
            );
      if (koreanMismatch && english.isNotEmpty && postedEnglish == null) {
        throw _PublishMessageException(
          t.notice.write.result.additionalKoreanPosted,
        );
      }
      final deadline = draft.deadline ?? notice.currentDeadline;
      final deadlineChanged =
          deadline != null &&
          notice.currentDeadline?.isAtSameMomentAs(deadline) != true;

      var contentId = matchedKorean?.id;
      if (unsent.isNotEmpty || deadlineChanged) {
        final added = await _repository.addAdditionalContent(
          id: id,
          content: unsent,
          deadline: deadline,
        );
        contentId ??= added.lastContentId;
      }

      if (contentId != null && english.isNotEmpty) {
        final existingEnglish = notice.additionalContents.firstWhereOrNull(
          (entry) =>
              entry.id == contentId &&
              entry.lang == Language.en &&
              entry.content.isNotEmpty,
        );
        if (existingEnglish == null) {
          await _repository.writeForeign(
            id: id,
            contentId: contentId,
            content: english,
            deadline: deadline,
            lang: Language.en,
          );
        } else if (existingEnglish.content != english) {
          keptPosted = true;
        }
      }
    }

    // Everything is posted. Failing to read it back is not a failed publish.
    _editBase = null;
    final issue = keptPosted ? NoticePublishIssue.postedKept : null;
    try {
      final refreshed = await _repository.getNotice(id, getAllLanguages: true);
      V5FeedCubit.notifyUpdated(refreshed);
      return (notice: refreshed, issue: issue);
    } catch (_) {
      return (
        notice: notice,
        issue: issue ?? NoticePublishIssue.refreshFailed,
      );
    }
  }
}

extension on NoticeEntity {
  bool get hasEnglish =>
      langs.contains(Language.en) || contents.containsKey(Language.en);
}

class _PublishMessageException implements Exception {
  const _PublishMessageException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// What the author should know after a publish that still went through.
enum NoticePublishIssue {
  /// The Korean notice is posted, but its English version is not.
  englishMissing,

  /// A retry changed something an earlier attempt had already posted for good.
  postedKept,

  /// The edit is posted, but the updated notice could not be loaded.
  refreshFailed,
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
    NoticeEntity notice, {
    NoticePublishIssue? issue,
  }) = _Done;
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
