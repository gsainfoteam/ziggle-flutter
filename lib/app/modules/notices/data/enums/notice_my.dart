import '../../domain/enums/notice_type.dart';

enum NoticeMy {
  own,
  bookmarked;

  static NoticeMy? fromType(NoticeType type) => {
        NoticeType.written: own,
      }[type];
}
