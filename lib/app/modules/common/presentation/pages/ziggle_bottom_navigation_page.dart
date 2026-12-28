import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gist_chatbot_flutter/gist_chatbot_flutter.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/common/presentation/v5/ui_mode.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_experience_sheet.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_survey_sheet.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_tabs.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_navigation_bar.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/user/data/repositories/hive_setting_repository.dart';
import 'package:ziggle/app/modules/user/data/repositories/v5_survey_repository.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/app/values/palette.dart';
import 'package:ziggle/app/values/strings.dart';
import 'package:ziggle/gen/strings.g.dart';

@RoutePage()
class ZiggleBottomNavigationPage extends StatefulWidget {
  const ZiggleBottomNavigationPage({super.key});

  @override
  State<ZiggleBottomNavigationPage> createState() =>
      _ZiggleBottomNavigationPageState();
}

class _ZiggleBottomNavigationPageState extends State<ZiggleBottomNavigationPage>
    with AutoRouteAwareStateMixin<ZiggleBottomNavigationPage> {
  // GistChatbot 0.1.1 pops before its 180 ms reverse transition completes.
  static const _chatbotDismissDuration = Duration(milliseconds: 200);
  static const _events = [
    AnalyticsEvent.feed(),
    AnalyticsEvent.category(),
    AnalyticsEvent.profile(),
  ];
  final _useV5 = UiMode.useV5;
  AnalyticsEvent _currentEvent = _events.first;
  GistChatbot? _chatbot;
  bool _chatbotOpen = false;
  bool _v5PromptChecked = false;
  bool _promptOpen = false;

  /// Bumped whenever the chatbot is reset, so an open that is still waiting
  /// for the bar to slide away does not resume under a different account.
  int _chatbotSession = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_maybeShowV5ExperiencePrompt());
    });
  }

  bool get _isCurrentRoute => ModalRoute.isCurrentOf(context) ?? true;

  Future<bool> _maybeShowRevertSurvey() async {
    if (_useV5 || !mounted || _promptOpen || !_isCurrentRoute) return false;
    final surveyRepo = sl.maybeGet<V5SurveyRepository>();
    if (surveyRepo == null || !surveyRepo.consumePendingRevertPrompt()) {
      return false;
    }
    _promptOpen = true;
    try {
      await showV5RevertSurveySheet(context);
    } finally {
      _promptOpen = false;
    }
    return true;
  }

  Future<void> _maybeShowV5ExperiencePrompt() async {
    if (!mounted || _promptOpen || !_isCurrentRoute) return;
    final checkExperience = !_v5PromptChecked;
    _v5PromptChecked = true;

    if (await _maybeShowRevertSurvey() || !checkExperience || !mounted) return;
    if (_promptOpen || !_isCurrentRoute) {
      _v5PromptChecked = false;
      return;
    }

    final settings = sl.maybeGet<HiveSettingRepository>();
    if (settings == null || settings.v5PromptShown) return;

    if (_useV5) {
      unawaited(_markV5PromptShown(settings));
      return;
    }

    _promptOpen = true;
    unawaited(_markV5PromptShown(settings));
    final bool? tryV5;
    try {
      tryV5 = await showV5ExperienceSheet(context);
    } finally {
      _promptOpen = false;
    }
    if (tryV5 == true && mounted) {
      await UiMode.change(context, true, source: UiModeChangeSource.prompt);
    }
  }

  Future<void> _markV5PromptShown(HiveSettingRepository settings) async {
    try {
      await settings.setV5PromptShown(true);
    } catch (_) {}
  }

  @override
  void didPopNext() {
    AnalyticsRepository.pageView(_currentEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_maybeShowV5ExperiencePrompt());
    });
  }

  Future<void> _openChatbot([BuildContext? toastContext]) async {
    if (_chatbotOpen) return;
    final key = Strings.chatbotWidgetKey;
    final currentToastContext =
        toastContext != null && toastContext.mounted ? toastContext : context;
    if (key.isEmpty) {
      currentToastContext.showToast(
        currentToastContext.t.navigation.chatbotUnavailable,
      );
      return;
    }
    setState(() => _chatbotOpen = true);
    if (ZiggleNavigationBar.isNative) {
      // Let the native bar and button slide off screen first. UIKit draws
      // them above every Flutter route, so they would show through the
      // modal, and the glass views paint a black outline while a blur is
      // composited over them.
      final session = _chatbotSession;
      await Future<void>.delayed(ZiggleNavigationBar.hideDuration);
      if (!mounted) return;
      if (session != _chatbotSession) {
        // The account changed while waiting; bring the bar back instead.
        setState(() => _chatbotOpen = false);
        return;
      }
    }
    try {
      _chatbot ??= GistChatbot(
        config: GistChatbotConfig(
          widgetKey: key,
          colors: const GistChatbotColors(
            primary: Palette.primary,
            button: Palette.primary,
            userMessageBg: Palette.primary,
          ),
        ),
      );
      await _chatbot!.open(context);
    } catch (_) {
      final errContext =
          toastContext != null && toastContext.mounted ? toastContext : context;
      if (errContext.mounted) {
        errContext.showToast(errContext.t.navigation.chatbotUnavailable);
      }
    } finally {
      await Future<void>.delayed(_chatbotDismissDuration);
      if (mounted) setState(() => _chatbotOpen = false);
    }
  }

  void _resetChatbot() {
    _chatbotSession++;
    // Let the modal finish its reverse transition before disposing its controller.
    final chatbot = _chatbot;
    _chatbot = null;
    if (chatbot == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Logout can dispose this shell while Navigator is updating its stack.
      chatbot.close();
      Future<void>.delayed(_chatbotDismissDuration, () {
        chatbot.dispose();
      });
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _resetChatbot();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Anything stacked above this shell, pushed pages as well as dialogs and
    // sheets, makes the route stop being current. The native bar is drawn
    // above all Flutter content, so it has to leave the screen then.
    final covered = !(ModalRoute.isCurrentOf(context) ?? true);
    return BlocListener<UserBloc, UserState>(
      listenWhen: (previous, current) =>
          previous.user?.uuid != current.user?.uuid,
      listener: (_, _) => _resetChatbot(),
      child: _useV5
          ? V5Tabs(
              obscured: _chatbotOpen || covered,
              onChatbotPressed: _openChatbot,
              onPageChanged: (event) => _currentEvent = event,
            )
          : AutoTabsRouter.tabBar(
              physics: const NeverScrollableScrollPhysics(),
              routes: const [FeedRoute(), CategoryRoute(), ProfileRoute()],
              builder: (context, child, tabController) {
                _currentEvent = _events[tabController.index];
                return Scaffold(
                  // Only the floating native bar wants the body drawn beneath it.
                  extendBody: ZiggleNavigationBar.isNative,
                  body: child,
                  floatingActionButton: ZiggleNavigationBar.isNative
                      ? null
                      : ZiggleChatbotButton(onPressed: _openChatbot),
                  bottomNavigationBar: ZiggleNavigationBar(
                    selectedIndex: tabController.index,
                    obscured: _chatbotOpen || covered,
                    onDestinationSelected: (index) {
                      AnalyticsRepository.click(_events[index]);
                      context.tabsRouter.setActiveIndex(index);
                    },
                    onChatbotPressed: _openChatbot,
                  ),
                );
              },
            ),
    );
  }
}
