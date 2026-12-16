import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:ziggle/app/modules/common/presentation/v5/ui_mode.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_dialog.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_haptics.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/user/domain/entities/user_entity.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/auth_bloc.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/app/modules/user/presentation/pages/setting_page.dart';
import 'package:ziggle/app/modules/user/presentation/v5/v5_menu.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/app/values/strings.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

class V5ProfilePage extends StatelessWidget {
  const V5ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final copy = context.t.v5;
    final icons = Assets.icons.v5;
    return Scaffold(
      backgroundColor: V5.gray50,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SafeArea(
            bottom: false,
            child: Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              alignment: Alignment.centerLeft,
              child: Text(context.t.user.myInfo, style: V5.title20),
            ),
          ),
          Expanded(
            child: ListView(
              primary: false,
              padding: EdgeInsets.fromLTRB(
                16,
                8,
                16,
                MediaQuery.paddingOf(context).bottom + 16,
              ),
              children: [
                BlocBuilder<UserBloc, UserState>(
                  buildWhen: (_, current) => current.isLoaded,
                  builder: (context, state) => switch (state.user) {
                    final user? => _ProfileCard(user: user),
                    null => const SizedBox.shrink(),
                  },
                ),
                const SizedBox(height: 12),
                const V5UiModeCard(),
                const SizedBox(height: 12),
                V5MenuCard(
                  rows: [
                    V5MenuRow(
                      icon: icons.account,
                      title: context.t.user.account.title,
                      subtitle: copy.accountHint,
                      trailing: icons.accountChevron.svg(width: 18, height: 18),
                      onTap: () {
                        AnalyticsRepository.click(
                          const AnalyticsEvent.profileEditAccount(),
                        );
                        openAccountManagement();
                      },
                    ),
                    V5MenuRow(
                      icon: icons.myNotices,
                      title: copy.myNotices,
                      trailing: const V5Chevron(),
                      onTap: () {
                        AnalyticsRepository.click(
                          const AnalyticsEvent.profileMyNotices(),
                        );
                        ListRoute(type: NoticeType.written).push(context);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                V5MenuCard(
                  rows: [
                    V5MenuRow(
                      icon: icons.settings,
                      title: context.t.user.setting.title,
                      subtitle: copy.settingHint,
                      trailing: const V5Chevron(),
                      onTap: () {
                        AnalyticsRepository.click(
                          const AnalyticsEvent.profileSetting(),
                        );
                        const SettingRoute().push(context);
                      },
                    ),
                    V5MenuRow(
                      icon: icons.feedback,
                      title: context.t.user.feedback,
                      trailing: const V5Chevron(),
                      onTap: () {
                        AnalyticsRepository.click(
                          const AnalyticsEvent.profileFeedback(),
                        );
                        launchUrlString(
                          Strings.heyDeveloperUrl(
                            UserBloc.userOrNull(context)?.email,
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                V5MenuCard(
                  rows: [
                    V5MenuRow(
                      icon: icons.logout,
                      title: context.t.user.account.logout,
                      onTap: () async {
                        final confirmed = await V5Dialog(
                          title: copy.logoutTitle,
                          confirmLabel: context.t.user.account.logout,
                        ).show(context);
                        if (!confirmed || !context.mounted) return;
                        AnalyticsRepository.click(
                          const AnalyticsEvent.profileLogout(
                            PageSource.profile,
                          ),
                        );
                        context.read<AuthBloc>().add(
                          const AuthEvent.logout(source: PageSource.profile),
                        );
                      },
                    ),
                    V5MenuRow(
                      icon: icons.withdraw,
                      title: context.t.user.account.withdraw,
                      danger: true,
                      onTap: () {
                        AnalyticsRepository.click(
                          const AnalyticsEvent.profileWithdraw(),
                        );
                        const WithdrawRoute().push(context);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class V5UiModeCard extends StatelessWidget {
  const V5UiModeCard({super.key});

  @override
  Widget build(BuildContext context) => V5MenuCard(
    rows: [
      V5MenuRow(
        icon: Assets.icons.v5.display,
        title: context.t.v5.useV5,
        subtitle: context.t.v5.newUiHint,
        trailing: V5Toggle(value: UiMode.useV5),
        onTap: () {
          V5Haptics.selection();
          UiMode.change(context, !UiMode.useV5);
        },
      ),
    ],
  );
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.user});

  final UserEntity user;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: V5.card,
      padding: const EdgeInsets.all(20),
      child: Row(
        spacing: 14,
        children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: V5.gray100,
              shape: BoxShape.circle,
            ),
            child: Assets.icons.v5.avatar.svg(width: 28, height: 28),
          ),
          Expanded(
            child: Column(
              spacing: 2,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.name,
                  style: V5.title20,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (user.studentId case final studentId?)
                  Text(
                    studentId,
                    style: V5.label14.copyWith(color: V5.gray600),
                  ),
                Text(
                  user.email,
                  style: V5.caption13.copyWith(color: V5.gray500),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
