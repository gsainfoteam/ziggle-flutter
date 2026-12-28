import 'package:flutter/widgets.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_write_bloc.dart';
import 'package:ziggle/gen/strings.g.dart';

extension PublishIssueX on BuildContext {
  void showPublishIssue(NoticePublishIssue? issue) {
    if (issue == null) return;
    final messages = t.notice.write.result;
    showToast(
      switch (issue) {
        NoticePublishIssue.englishMissing => messages.englishMissing,
        NoticePublishIssue.postedKept => messages.postedKept,
        NoticePublishIssue.refreshFailed => messages.refreshFailed,
      },
      duration: const Duration(seconds: 4),
    );
  }
}
