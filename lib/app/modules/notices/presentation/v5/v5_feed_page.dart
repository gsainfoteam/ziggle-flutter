import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_haptics.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_survey_banner.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

import 'v5_feed_cubit.dart';
import 'v5_notice_list.dart';

class V5FeedPage extends StatelessWidget {
  const V5FeedPage({super.key});

  @override
  Widget build(BuildContext context) {
    final labels = context.t.v5;
    final category = context.select(
      (V5FeedCubit cubit) => cubit.state.category,
    );
    final tabs = {
      NoticeType.all: labels.all,
      NoticeType.academic: labels.academic,
      NoticeType.recruit: labels.recruit,
      NoticeType.event: labels.event,
      NoticeType.general: labels.general,
      NoticeType.deadline: labels.deadline,
    };
    return ColoredBox(
      color: V5.gray50,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            SizedBox(
              height: 50,
              child: Padding(
                padding: const EdgeInsets.only(left: 16, right: 8),
                child: Row(
                  children: [
                    Assets.icons.v5.logo.svg(),
                    const SizedBox(width: 8),
                    Assets.icons.v5.zgl.svg(semanticsLabel: 'zgl'),
                    const Spacer(),
                    IconButton(
                      tooltip: labels.search,
                      constraints: const BoxConstraints.tightFor(
                        width: 50,
                        height: 50,
                      ),
                      icon: Assets.icons.v5.search.svg(),
                      onPressed: () {
                        AnalyticsRepository.click(
                          const AnalyticsEvent.search(PageSource.feed),
                        );
                        const SearchRoute().push(context);
                      },
                    ),
                  ],
                ),
              ),
            ),
            SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final tab in tabs.entries)
                    Semantics(
                      button: true,
                      selected: category == tab.key,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (tab.key != category) V5Haptics.selection();
                          context.read<V5FeedCubit>().select(tab.key);
                        },
                        child: Container(
                          alignment: Alignment.center,
                          constraints: const BoxConstraints(minWidth: 80),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          foregroundDecoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: category == tab.key
                                    ? V5.gray900
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                          ),
                          child: Text(
                            tab.value,
                            style: V5.label16Semi.copyWith(
                              color: category == tab.key
                                  ? V5.gray900
                                  : V5.gray500,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: V5NoticeList(
                key: ValueKey(category),
                tab: V5List.feed,
                header: category == NoticeType.all
                    ? const V5SurveyBannerSlot()
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
