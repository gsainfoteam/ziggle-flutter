import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

import 'v5_feed_cubit.dart';
import 'v5_notice_list.dart';

@RoutePage()
class V5WrittenNoticesPage extends StatefulWidget {
  const V5WrittenNoticesPage({super.key});

  @override
  State<V5WrittenNoticesPage> createState() => _V5WrittenNoticesPageState();
}

class _V5WrittenNoticesPageState extends State<V5WrittenNoticesPage>
    with AutoRouteAwareStateMixin<V5WrittenNoticesPage> {
  late final V5FeedCubit _cubit = V5FeedCubit(sl())..load(V5List.written);

  @override
  void dispose() {
    unawaited(_cubit.close());
    super.dispose();
  }

  @override
  void didPush() =>
      AnalyticsRepository.pageView(AnalyticsEvent.list(NoticeType.written));

  @override
  void didPopNext() {
    AnalyticsRepository.pageView(AnalyticsEvent.list(NoticeType.written));
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: BlocProvider.value(
        value: _cubit,
        child: const Scaffold(
          backgroundColor: V5.gray50,
          body: Column(
            children: [
              _Nav(),
              Expanded(child: V5NoticeList(tab: V5List.written)),
            ],
          ),
        ),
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
                        const AnalyticsEvent.back(PageSource.list),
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
                  context.t.v5.myNotices,
                  style: V5.nav17,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
