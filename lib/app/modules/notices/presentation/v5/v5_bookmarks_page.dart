import 'package:auto_route/auto_route.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/gen/strings.g.dart';

import 'v5_feed_cubit.dart';
import 'v5_notice_list.dart';

@RoutePage()
class V5BookmarksPage extends StatefulWidget {
  const V5BookmarksPage({super.key});

  @override
  State<V5BookmarksPage> createState() => _V5BookmarksPageState();
}

class _V5BookmarksPageState extends State<V5BookmarksPage>
    with AutoRouteAwareStateMixin<V5BookmarksPage> {
  @override
  void initState() {
    super.initState();
    context.read<V5FeedCubit>().load(V5List.bookmarks);
  }

  @override
  void didInitTabRoute(TabPageRoute? previousRoute) =>
      AnalyticsRepository.pageView(const AnalyticsEvent.bookmarks());

  @override
  void didChangeTabRoute(previousRoute) =>
      AnalyticsRepository.pageView(const AnalyticsEvent.bookmarks());

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: V5.gray50,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Container(
              height: 56,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(context.t.v5.bookmarks, style: V5.title20),
            ),
            const Expanded(child: V5NoticeList(tab: V5List.bookmarks)),
          ],
        ),
      ),
    );
  }
}
