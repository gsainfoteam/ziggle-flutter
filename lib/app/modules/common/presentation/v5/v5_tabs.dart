import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/presentation/v5/v5_feed_cubit.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/strings.g.dart';

import 'v5_haptics.dart';
import 'v5_navigation_bar.dart';
import 'v5_style.dart';
import 'v5_toast.dart';

class V5Tabs extends StatelessWidget {
  const V5Tabs({
    super.key,
    required this.obscured,
    required this.onChatbotPressed,
    required this.onPageChanged,
  });

  final bool obscured;
  final ValueChanged<BuildContext> onChatbotPressed;
  final ValueChanged<AnalyticsEvent> onPageChanged;

  static const _events = [
    AnalyticsEvent.feed(),
    AnalyticsEvent.bookmarks(),
    AnalyticsEvent.profile(),
  ];

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => V5FeedCubit(sl())..load(V5List.feed),
      child: AutoTabsRouter(
        routes: const [FeedRoute(), V5BookmarksRoute(), ProfileRoute()],
        builder: (context, child) {
          final tabs = AutoTabsRouter.of(context);
          onPageChanged(_events[tabs.activeIndex]);
          return V5ToastTabBarScope(
            child: Builder(
              builder: (context) => Scaffold(
                backgroundColor: V5.gray50,
                extendBody: true,
                body: child,
                bottomNavigationBar: V5NavigationBar(
                  selectedIndex: tabs.activeIndex,
                  obscured: obscured,
                  onChatbotPressed: () => onChatbotPressed(context),
                  onDestinationSelected: (index) {
                    if (index != tabs.activeIndex) V5Haptics.selection();
                    AnalyticsRepository.click(_events[index]);
                    tabs.setActiveIndex(index);
                  },
                  onWritePressed: () {
                    AnalyticsRepository.click(const AnalyticsEvent.write());
                    if (UserBloc.userOrNull(context) == null) {
                      return context.showToast(
                        context.t.user.login.description,
                      );
                    }
                    const NoticeWriteBodyRoute().push(context);
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
