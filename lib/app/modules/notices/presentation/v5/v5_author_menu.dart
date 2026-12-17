import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_dialog.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_pressable.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_bloc.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

class V5AuthorMenu extends StatelessWidget {
  const V5AuthorMenu({super.key, required this.notice});
  final NoticeEntity notice;

  Future<void> _confirm(BuildContext context, {required bool delete}) async {
    final t = context.t.v5;
    AnalyticsRepository.click(
      delete
          ? AnalyticsEvent.noticeDelete(notice.id)
          : AnalyticsEvent.noticeSendNotification(notice.id),
    );
    final confirmed = await V5Dialog(
      title: delete ? t.deleteTitle : t.sendNowTitle,
      description: delete ? t.deleteDescription : t.sendNowDescription,
      confirmLabel: delete
          ? context.t.notice.settings.delete.action
          : t.sendNow,
      danger: delete,
    ).show(context);
    if (!confirmed || !context.mounted) return;
    final bloc = context.read<NoticeBloc>();
    if (delete) {
      bloc.add(const NoticeEvent.delete());
    } else if (bloc.state.entity?.isPublished == false) {
      bloc.add(const NoticeEvent.sendNotification());
    }
  }

  @override
  Widget build(BuildContext context) {
    final icons = Assets.icons.v5;
    final labels = context.t.notice.settings;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: V5.gray50,
        border: Border.symmetric(horizontal: BorderSide(color: V5.gray300)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          spacing: 20,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Action(
              icon: icons.edit,
              label: labels.edit.action,
              onTap: () {
                AnalyticsRepository.click(AnalyticsEvent.noticeEdit(notice.id));
                const NoticeEditRoute().push(context);
              },
            ),
            _Action(
              icon: icons.trash,
              label: labels.delete.action,
              onTap: () => _confirm(context, delete: true),
            ),
            if (!notice.isPublished)
              Column(
                spacing: 10,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Action(
                    icon: icons.detailBell,
                    label: labels.sendNotification.action,
                    onTap: () => _confirm(context, delete: false),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xfffff4f0),
                      border: Border.all(color: V5.orange500),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 5,
                        children: [
                          icons.alertTriangle.svg(),
                          Flexible(
                            child: Text(
                              labels.sendNotification.caution,
                              style: V5.caption12.copyWith(
                                color: V5.orange500,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap});
  final SvgGenImage icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: ZigglePressable(
      behavior: HitTestBehavior.opaque,
      haptic: false,
      onPressed: onTap,
      child: Row(
        spacing: 10,
        children: [
          icon.svg(),
          Flexible(
            child: Text(
              label,
              style: V5.label16.copyWith(
                color: const Color(0xff6e6e73),
                height: 1.25,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
