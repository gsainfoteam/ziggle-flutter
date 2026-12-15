import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/common/presentation/v5/ui_mode.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/language.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/user/domain/repositories/language_setting_repository.dart';
import 'package:ziggle/app/modules/user/domain/repositories/notification_setting_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/developer_option_bloc.dart';
import 'package:ziggle/app/modules/user/presentation/v5/v5_menu.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/app/values/strings.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

class V5SettingPage extends StatelessWidget {
  const V5SettingPage({super.key});

  static const _languages = [
    (AppLocale.ko, Language.ko, '한국어'),
    (AppLocale.en, Language.en, 'English'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.t.user;
    final copy = context.t.v5;
    final locale = context.t.$meta.locale;
    final developer = context.watch<DeveloperOptionBloc>().state;
    return Scaffold(
      backgroundColor: V5.gray50,
      body: Column(
        children: [
          const _Nav(),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                MediaQuery.paddingOf(context).bottom + 16,
              ),
              child: Column(
                spacing: 8,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SectionTitle(t.setting.notification.title),
                  const V5MenuCard(rows: [_NotificationRow()]),
                  _SectionTitle(copy.display),
                  V5MenuCard(
                    rows: [
                      V5MenuRow(
                        icon: Assets.icons.v5.display,
                        title: context.t.v5.useV5,
                        subtitle: copy.newUiHint,
                        trailing: V5Toggle(value: UiMode.useV5),
                        onTap: () => UiMode.change(context, !UiMode.useV5),
                      ),
                    ],
                  ),
                  _SectionTitle(t.setting.language.title),
                  V5MenuCard(
                    rows: [
                      for (final (appLocale, language, name) in _languages)
                        V5MenuRow(
                          title: name,
                          trailing: appLocale == locale
                              ? Semantics(
                                  selected: true,
                                  child: Assets.icons.v5.check.svg(
                                    width: 20,
                                    height: 20,
                                  ),
                                )
                              : null,
                          onTap: appLocale == locale
                              ? null
                              : () {
                                  AnalyticsRepository.click(
                                    AnalyticsEvent.profileSettingLanguage(
                                      appLocale,
                                    ),
                                  );
                                  LocaleSettings.setLocale(appLocale);
                                  sl<LanguageSettingRepository>().setLanguage(
                                    language,
                                  );
                                  context.router.replaceAll([SplashRoute()]);
                                },
                        ),
                    ],
                  ),
                  _SectionTitle(t.setting.information.title),
                  V5MenuCard(
                    rows: [
                      V5MenuRow(
                        title: copy.termsOfService,
                        trailing: const V5Chevron(),
                        onTap: () {
                          AnalyticsRepository.click(
                            const AnalyticsEvent.profileSettingInformationTos(),
                          );
                          launchUrlString(Strings.termsOfServiceUrl);
                        },
                      ),
                      V5MenuRow(
                        title: t.setting.information.privacyPolicy,
                        trailing: const V5Chevron(),
                        onTap: () {
                          AnalyticsRepository.click(
                            const AnalyticsEvent.profileSettingInformationPrivacy(),
                          );
                          launchUrlString(Strings.privacyPolicyUrl);
                        },
                      ),
                      V5MenuRow(
                        title: t.setting.information.openSourceLicense,
                        trailing: const V5Chevron(),
                        onTap: () {
                          AnalyticsRepository.click(
                            const AnalyticsEvent.profileSettingInformationLicense(),
                          );
                          const PackagesRoute().push(context);
                        },
                      ),
                    ],
                  ),
                  if (developer.enabled) ...[
                    _SectionTitle(t.developMode.title),
                    V5MenuCard(
                      rows: [
                        V5MenuRow(
                          title: t.developMode.disable,
                          onTap: () => context.read<DeveloperOptionBloc>().add(
                            const DeveloperOptionEvent.disable(),
                          ),
                        ),
                        V5MenuRow(
                          title: t.developMode.toggleChannel(
                            channel: developer.apiChannel.name,
                          ),
                          onTap: () {
                            context.read<DeveloperOptionBloc>().add(
                              const DeveloperOptionEvent.toggleChannel(),
                            );
                            context.router.replaceAll([SplashRoute()]);
                          },
                        ),
                      ],
                    ),
                  ],
                  const _Footer(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Nav extends StatelessWidget {
  const _Nav();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: 50,
        child: Padding(
          padding: const EdgeInsets.only(left: 12, right: 16),
          child: Row(
            children: [
              SizedBox(
                width: 100,
                child: Semantics(
                  identifier: 'back',
                  button: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      AnalyticsRepository.click(
                        const AnalyticsEvent.back(PageSource.setting),
                      );
                      context.maybePop();
                    },
                    child: Row(
                      children: [
                        Assets.icons.v5.back.svg(width: 24, height: 24),
                        Flexible(
                          child: Text(
                            context.t.user.myInfo,
                            style: V5.label14,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  context.t.user.setting.title,
                  style: V5.nav17,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(width: 100),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
      child: Text(title, style: V5.label14Bold.copyWith(color: V5.gray500)),
    );
  }
}

class _NotificationRow extends StatefulWidget {
  const _NotificationRow();

  @override
  State<_NotificationRow> createState() => _NotificationRowState();
}

class _NotificationRowState extends State<_NotificationRow> {
  late final AppLifecycleListener _lifecycle;
  bool _enabled = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    _refresh();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final enabled = await sl<NotificationSettingRepository>()
        .isNotificationEnabled();
    if (mounted) setState(() => _enabled = enabled);
  }

  Future<void> _toggle() async {
    // The system owns the permission, so only its settings can revoke it.
    if (_enabled) {
      await openAppSettings();
      return;
    }
    AnalyticsRepository.click(
      const AnalyticsEvent.profileSettingEnableNotification(),
    );
    await sl<NotificationSettingRepository>().enableNotification();
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final copy = context.t.v5;
    return V5MenuRow(
      icon: Assets.icons.v5.bell,
      title: context.t.user.setting.notification.title,
      subtitle: _enabled ? copy.notificationOn : copy.notificationOff,
      trailing: V5Toggle(value: _enabled),
      onTap: _toggle,
    );
  }
}

class _Footer extends StatefulWidget {
  const _Footer();

  @override
  State<_Footer> createState() => _FooterState();
}

class _FooterState extends State<_Footer> {
  static const _developerModeTaps = 10;
  final _packageInfo = PackageInfo.fromPlatform();
  int _taps = 0;

  void _onTeamTap() {
    final bloc = context.read<DeveloperOptionBloc>();
    if (bloc.state.enabled) return;
    setState(() => _taps = (_taps + 1) % _developerModeTaps);
    if (_taps > 0) return;
    context.showToast(context.t.user.developMode.enabled);
    bloc.add(const DeveloperOptionEvent.enable());
  }

  @override
  Widget build(BuildContext context) {
    final style = V5.caption12.copyWith(color: V5.gray400);
    final remaining = _developerModeTaps - _taps;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          FutureBuilder(
            future: _packageInfo,
            builder: (context, snapshot) => Text(
              snapshot.hasData ? 'v${snapshot.data!.version}' : '',
              style: style,
            ),
          ),
          GestureDetector(
            onTap: _onTeamTap,
            child: Text(
              remaining < _developerModeTaps / 2
                  ? '$remaining'
                  : context.t.v5.team,
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}
