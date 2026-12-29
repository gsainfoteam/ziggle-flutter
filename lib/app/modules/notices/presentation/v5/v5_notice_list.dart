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
  const V5NoticeList({
    super.key,
    required this.tab,
    this.header,
    this.headerSlivers = const [],
    this.controller,
  });
  final V5List tab;
  final Widget? header;
  final List<Widget> headerSlivers;
  final ScrollController? controller;

  @override
  State<V5NoticeList> createState() => _V5NoticeListState();
}

class _V5NoticeListState extends State<V5NoticeList> {
  static const _maxEmptyAutoLoads = 5;

  ScrollController? _ownedController;
  int _emptyAutoLoads = 0;
  bool _emptyAutoLoadScheduled = false;

  ScrollController get _controller =>
      widget.controller ?? (_ownedController ??= ScrollController());

  @override
  void didUpdateWidget(V5NoticeList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab != widget.tab) {
      _emptyAutoLoads = 0;
    }
    if (oldWidget.controller == null && widget.controller != null) {
      _ownedController?.dispose();
      _ownedController = null;
    }
  }

  @override
  void dispose() {
    _ownedController?.dispose();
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
    final compact = tab != V5List.feed;
    final source = tab == V5List.feed ? PageSource.feed : PageSource.list;
    final cubit = context.read<V5FeedCubit>();
    final state = context.select(
      (V5FeedCubit c) => switch (tab) {
        V5List.feed => c.state.feed,
        V5List.bookmarks => c.state.bookmarks,
        V5List.written => c.state.written,
      },
    );
    final failed = state.mapOrNull(error: (_) => true) ?? false;
    if (state.notices.isNotEmpty || state == const NoticeListState.initial()) {
      _emptyAutoLoads = 0;
    }
    final canAutoLoadEmpty =
        !failed &&
        state.notices.isEmpty &&
        state.notices.length < state.total &&
        _emptyAutoLoads < _maxEmptyAutoLoads;
    if (canAutoLoadEmpty && !state.isLoading && !_emptyAutoLoadScheduled) {
      _emptyAutoLoadScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _emptyAutoLoadScheduled = false;
        if (!mounted) return;
        _emptyAutoLoads++;
        cubit.load(tab, more: true);
      });
    }
    final loading =
        state.showLoading ||
        state == const NoticeListState.initial() ||
        canAutoLoadEmpty;
    final hasHeaderSlivers = widget.headerSlivers.isNotEmpty;
    final listTopPadding = compact ? 8.0 : (hasHeaderSlivers ? 0.0 : 14.0);

    List<Widget> bodySlivers() => [
      if (widget.header case final header?)
        SliverToBoxAdapter(child: header),
      if (state.notices.isEmpty && !failed)
        SliverFillRemaining(
          hasScrollBody: false,
          // The 393 × 852 reference places the icon at y=320.
          child: Align(
            alignment: const Alignment(0, -0.32),
            child: switch (tab) {
              V5List.bookmarks => _EmptyList(
                icon: Assets.icons.v5.emptyBookmark.svg(),
                title: context.t.v5.noBookmarks,
                hint: context.t.v5.bookmarkHint,
              ),
              V5List.written => _EmptyList(
                icon: Assets.icons.v5.myNotices.svg(
                  width: 28,
                  height: 28,
                  colorFilter: const ColorFilter.mode(
                    V5.gray400,
                    BlendMode.srcIn,
                  ),
                ),
                title: context.t.v5.noWrittenNotices,
                hint: context.t.v5.writtenNoticesHint,
              ),
              V5List.feed => Text(
                context.t.v5.empty,
                style: V5.label16,
              ),
            },
          ),
        ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(16, listTopPadding, 16, 0),
        sliver: SliverList.separated(
          itemCount: state.notices.length,
          separatorBuilder: (_, _) => SizedBox(height: compact ? 12 : 8),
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
                  haptic: () =>
                      V5Haptics.fire(!notice.reacted(NoticeReaction.like)),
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
            onPressed: () {
              _emptyAutoLoads = 0;
              cubit.retry(tab);
            },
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
          child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 12),
        ),
    ];

    if (hasHeaderSlivers) {
      return NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) {
          if (notification.depth == 0 &&
              notification.metrics.axis == Axis.vertical &&
              !loading &&
              !failed &&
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
            if (!loading && !failed) cubit.load(tab, more: true);
          },
          slivers: [
            V5SliverRefreshControl(
              onRefresh: () {
                _emptyAutoLoads = 0;
                return cubit.load(tab);
              },
            ),
            ...widget.headerSlivers,
            if (loading)
              const SliverToBoxAdapter(
                child: V5FeedSkeleton(
                  key: ValueKey('skeleton'),
                  bookmarks: false,
                  topPadding: 0,
                  shrinkWrap: true,
                ),
              )
            else
              ...bodySlivers(),
          ],
        ),
      );
    }

    return AnimatedSwitcher(
      duration: V5SkeletonImage.fadeDuration,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: loading
          ? V5FeedSkeleton(
              key: const ValueKey('skeleton'),
              bookmarks: compact,
              topPadding: listTopPadding,
            )
          : NotificationListener<ScrollMetricsNotification>(
              key: const ValueKey('content'),
              onNotification: (notification) {
                // Removing bookmarks can leave a page too short to scroll.
                if (notification.depth == 0 &&
                    notification.metrics.axis == Axis.vertical &&
                    !failed &&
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
                  V5SliverRefreshControl(
                    onRefresh: () {
                      _emptyAutoLoads = 0;
                      return cubit.load(tab);
                    },
                  ),
                  ...bodySlivers(),
                ],
              ),
            ),
    );
  }
}

class _EmptyList extends StatelessWidget {
  const _EmptyList({
    required this.icon,
    required this.title,
    required this.hint,
  });

  final Widget icon;
  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        CircleAvatar(
          backgroundColor: V5.gray100,
          radius: 32,
          child: icon,
        ),
        Text(title, style: V5.label16Semi),
        Text(
          hint,
          textAlign: TextAlign.center,
          style: V5.caption13.copyWith(color: V5.gray500),
        ),
      ],
    );
  }
}
