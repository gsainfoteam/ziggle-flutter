import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_lottie.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_skeleton.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_time_ago.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/domain/enums/notice_type.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_list_bloc.dart';
import 'package:ziggle/app/modules/notices/presentation/widgets/infinite_scroll.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

import 'v5_category_tag.dart';

class V5SearchPage extends StatefulWidget {
  const V5SearchPage({super.key});

  @override
  State<V5SearchPage> createState() => _V5SearchPageState();
}

class _V5SearchPageState extends State<V5SearchPage> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  String _query = '';

  void _search(String text) {
    _debounce?.cancel();
    final query = text.trim();
    setState(() {
      if (query.isEmpty) _query = '';
    });
    if (query.isEmpty) return;
    _debounce = Timer(
      const Duration(milliseconds: 250),
      () => setState(() => _query = query),
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final icons = Assets.icons.v5;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 56,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: V5.gray100,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          spacing: 8,
                          children: [
                            icons.magnifier.svg(),
                            Expanded(
                              child: TextField(
                                controller: _controller,
                                focusNode: _focus,
                                autofocus: true,
                                onChanged: _search,
                                textInputAction: TextInputAction.search,
                                cursorColor: V5.orange500,
                                cursorWidth: 2,
                                cursorHeight: 20,
                                style: V5.body15,
                                decoration: InputDecoration.collapsed(
                                  hintText: context.t.v5.search,
                                  hintStyle: V5.body15.copyWith(
                                    color: V5.gray400,
                                  ),
                                ),
                              ),
                            ),
                            if (_controller.text.isNotEmpty)
                              Semantics(
                                label: context.t.v5.clear,
                                button: true,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    _controller.clear();
                                    _search('');
                                    _focus.requestFocus();
                                  },
                                  child: SizedBox(
                                    height: 44,
                                    child: Center(child: icons.clear.svg()),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => context.router.maybePop(),
                      child: Center(
                        child: Text(context.t.common.cancel, style: V5.label16),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: _controller.text.trim().isEmpty
                  ? const _EmptySearch()
                  : _query != _controller.text.trim()
                  ? const SizedBox.shrink()
                  : BlocProvider(
                      key: ValueKey(_query),
                      create: (_) => sl<NoticeListBloc>()
                        ..add(
                          NoticeListEvent.load(NoticeType.all, query: _query),
                        ),
                      child: _Results(query: _query),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptySearch extends StatelessWidget {
  const _EmptySearch({super.key, this.query});
  final String? query;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: const Alignment(0, -0.19),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: V5.gray50,
              child: Assets.icons.v5.emptySearch.svg(),
            ),
            Text(
              query == null
                  ? context.t.v5.searchHint
                  : context.t.v5.noResults(query: query!),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: V5.body15.copyWith(color: V5.gray500),
            ),
          ],
        ),
      ),
    );
  }
}

class _Results extends StatelessWidget {
  const _Results({required this.query});
  final String query;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<NoticeListBloc, NoticeListState>(
      builder: (context, state) {
        final failed = state.mapOrNull(error: (_) => true) ?? false;
        Widget retryButton() => TextButton(
          onPressed: () => NoticeListBloc.retry(context),
          child: Text(context.t.v5.retry),
        );
        final Widget body;
        if (state.showLoading || state == const NoticeListState.initial()) {
          body = const V5SearchSkeleton(key: ValueKey('skeleton'));
        } else if (state.notices.isEmpty) {
          body = failed
              ? Center(key: const ValueKey('error'), child: retryButton())
              : _EmptySearch(key: const ValueKey('empty'), query: query);
        } else {
          body = InfiniteScroll(
            key: const ValueKey('results'),
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            onLoadMore: () => context.read<NoticeListBloc>().add(
              const NoticeListEvent.loadMore(),
            ),
            slivers: [
              V5SliverRefreshControl(
                onRefresh: () => NoticeListBloc.refresh(context),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 4)),
              SliverList.builder(
                itemCount: state.notices.length,
                itemBuilder: (context, index) {
                  final notice = state.notices[index];
                  return InkWell(
                    onTap: () {
                      AnalyticsRepository.click(
                        AnalyticsEvent.notice(notice.id, PageSource.search),
                      );
                      SingleNoticeShellRoute(notice: notice).push(context);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 14,
                      ),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: V5.gray200)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 6,
                        children: [
                          Row(
                            spacing: 8,
                            children: [
                              V5CategoryTag(notice: notice),
                              Expanded(
                                child: Text(
                                  '${notice.group?.name ?? notice.author.name} · ${v5TimeAgo(context, notice.createdAt)}',
                                  style: V5.caption13.copyWith(
                                    color: V5.gray600,
                                    letterSpacing: 0,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            notice.titles.current,
                            style: V5.title16Medium.copyWith(letterSpacing: 0),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              if (failed)
                SliverToBoxAdapter(child: Center(child: retryButton())),
            ],
          );
        }
        return AnimatedSwitcher(
          duration: V5SkeletonImage.fadeDuration,
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          child: body,
        );
      },
    );
  }
}
