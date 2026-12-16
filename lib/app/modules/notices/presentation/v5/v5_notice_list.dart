import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_haptics.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_lottie.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_skeleton.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/core/data/dio/status_code.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_reaction.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_list_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/cubit/share_cubit.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/infinite_scroll.dart';
import 'package:ziggle/app/modules/user/presentation/bloc/user_bloc.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

import 'v5_feed_cubit.dart';
import 'v5_notice_card.dart';

class V5NoticeList extends StatefulWidget {
  const V5NoticeList({super.key, required this.tab});
  final V5List tab;

  @override
  State<V5NoticeList> createState() => _V5NoticeListState();
}

class _V5NoticeListState extends State<V5NoticeList> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save(
    Future<void> Function() action, {
    required VoidCallback haptic,
  }) async {
    if (UserBloc.userOrNull(context) == null) {
      return context.showToast(context.t.user.login.description);
    }
    haptic();
    try {
      await action();
    } catch (e) {
      V5Haptics.error();
      if (mounted) {
        context.showToast(context.t.v5.saveFailed, statusCode: e.statusCode);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tab = widget.tab;
    final bookmarks = tab == V5List.bookmarks;
    final source = bookmarks ? PageSource.list : PageSource.feed;
    final cubit = context.read<V5FeedCubit>();
    final state = context.select(
      (V5FeedCubit c) => bookmarks ? c.state.bookmarks : c.state.feed,
    );
    final loading =
        state.showLoading || state == const NoticeListState.initial();
    final failed = state.mapOrNull(error: (_) => true) ?? false;
    return AnimatedSwitcher(
      duration: V5SkeletonImage.fadeDuration,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: loading
          ? V5FeedSkeleton(
              key: const ValueKey('skeleton'),
              bookmarks: bookmarks,
            )
          : NotificationListener<ScrollMetricsNotification>(
              key: const ValueKey('content'),
              onNotification: (notification) {
                // Removing bookmarks can leave a page too short to scroll.
                if (!failed &&
                    notification.metrics.maxScrollExtent == 0 &&
                    state.notices.isNotEmpty) {
                  cubit.load(tab, more: true);
                }
                return false;
              },
              child: InfiniteScroll(
                controller: _controller,
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                onLoadMore: () {
                  if (!failed) cubit.load(tab, more: true);
                },
                slivers: [
                  V5SliverRefreshControl(onRefresh: () => cubit.load(tab)),
                  if (state.notices.isEmpty && !failed)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      // The 393 × 852 reference places the icon at y=320.
                      child: Align(
                        alignment: const Alignment(0, -0.32),
                        child: bookmarks
                            ? const _EmptyBookmarks()
                            : Text(context.t.v5.empty, style: V5.label16),
                      ),
                    ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, bookmarks ? 8 : 9, 16, 0),
              sliver: SliverList.separated(
                itemCount: state.notices.length,
                separatorBuilder: (_, _) =>
                    SizedBox(height: bookmarks ? 12 : 8),
                itemBuilder: (context, index) {
                  final notice = state.notices[index];
                  return V5NoticeCard(
                    key: ValueKey(notice.id),
                    notice: notice,
                    onOpen: () {
                      AnalyticsRepository.click(
                        AnalyticsEvent.notice(notice.id, source),
                      );
                      SingleNoticeShellRoute(notice: notice).push(context);
                    },
                    onLike: () {
                      AnalyticsRepository.click(
                        AnalyticsEvent.noticeReaction(
                          notice.id,
                          NoticeReaction.like,
                          source,
                        ),
                      );
                      _save(
                        () => cubit.toggleLike(notice),
                        haptic: () => V5Haptics.fire(
                          !notice.reacted(NoticeReaction.like),
                        ),
                      );
                    },
                    onBookmark: () => _save(
                      () => cubit.toggleBookmark(notice),
                      haptic: V5Haptics.bookmark,
                    ),
                    onShare: () {
                      AnalyticsRepository.click(
                        AnalyticsEvent.noticeShare(notice.id, source),
                      );
                      context.read<ShareCubit>().share(notice);
                    },
                  );
                },
              ),
            ),
            if (failed)
              SliverToBoxAdapter(
                child: TextButton(
                  onPressed: () => cubit.load(tab),
                  child: Text(context.t.v5.retry),
                ),
              ),
            if (state.isLoading)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(child: V5LoadingIndicator()),
                ),
              ),
            if (state.notices.isNotEmpty)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: MediaQuery.paddingOf(context).bottom + 12,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyBookmarks extends StatelessWidget {
  const _EmptyBookmarks();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        CircleAvatar(
          backgroundColor: V5.gray100,
          radius: 32,
          child: Assets.icons.v5.emptyBookmark.svg(),
        ),
        Text(context.t.v5.noBookmarks, style: V5.label16Semi),
        Text(
          context.t.v5.bookmarkHint,
          textAlign: TextAlign.center,
          style: V5.caption13.copyWith(color: V5.gray500),
        ),
      ],
    );
  }
}
