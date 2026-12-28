import 'package:ziggle/app/modules/notices/domain/entities/notice_write_draft_entity.dart';

abstract class DraftSaveRepository {
  Future<void> saveDraft(NoticeWriteDraftEntity draft, {int? noticeId});
  Future<void> deleteDraft({int? noticeId});
  Future<NoticeWriteDraftEntity?> getDraft({int? noticeId});
}
