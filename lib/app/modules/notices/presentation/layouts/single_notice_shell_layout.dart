import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lottie/lottie.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/extensions/toast.dart';
import 'package:ziggle/app/modules/common/presentation/v5/ui_mode.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_button.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_lottie.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/route_entrance.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_app_bar.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_button.dart';
import 'package:ziggle/app/modules/core/domain/enums/page_source.dart';
import 'package:ziggle/app/modules/notices/domain/entities/notice_entity.dart';
import 'package:ziggle/app/modules/notices/presentation/bloc/notice_bloc.dart';
import 'package:ziggle/app/router.gr.dart';
import 'package:ziggle/app/values/palette.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

@RoutePage()
class SingleNoticeShellLayout extends StatelessWidget {
  SingleNoticeShellLayout({
    super.key,
    @PathParam() int? id,
    NoticeEntity? notice,
  }) : assert(id != null || notice != null),
       id = id ?? notice!.id,
       hasPreview = notice != null,
       notice = notice ?? NoticeEntity.fromId(id!);
  final int id;
  final bool hasPreview;
  final NoticeEntity notice;

  void _goBack(BuildContext context) {
    if (context.router.canPop()) {
      context.router.maybePop();
    } else {
      context.router.replaceAll([const FeedRoute()]);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      // Start loaded with the notice we were given, so the detail page is in
      // place from the first frame of the route transition. Starting empty
      // showed a bare loader for a frame and then built the whole page (and
      // its WebView) mid-transition, which made the page stutter in on iOS
      // and pop in without a transition on Android.
      create: (_) =>
          NoticeBloc(sl(), sl(), initial: hasPreview ? notice : null)
            ..add(NoticeEvent.load(notice)),
      child: BlocListener<NoticeBloc, NoticeState>(
        listener: (context, state) => state.mapOrNull<void>(
          error: (error) {
            if (error.entity != null) {
              context.showToast(error.message, statusCode: error.statusCode);
            }
          },
        ),
        child: BlocBuilder<NoticeBloc, NoticeState>(
          builder: (context, state) {
            if (state.entity == null) {
              final loadFailure = state.mapOrNull(error: (error) => error);
              if (loadFailure != null) {
                return _NoticeLoadErrorView(
                  statusCode: loadFailure.statusCode,
                  onRetry: () =>
                      context.read<NoticeBloc>().add(NoticeEvent.load(notice)),
                  onBack: () => _goBack(context),
                );
              }
              // The route has no Scaffold of its own; paint the page background
              // so the loader never shows the previous page through it.
              return ColoredBox(
                color: Palette.white,
                child: Center(
                  child: UiMode.useV5
                      ? const V5LoadingIndicator(size: 48)
                      : Lottie.asset(
                          Assets.lotties.loading,
                          height: MediaQuery.of(context).size.width * 0.2,
                          width: MediaQuery.of(context).size.width * 0.2,
                        ),
                ),
              );
            }
            // The detail page lives in a nested navigator whose own route never
            // animates; expose this route's transition to it.
            return RouteEntrance(
              animation: ModalRoute.of(context)?.animation,
              child: const AutoRouter(),
            );
          },
        ),
      ),
    );
  }
}

class _NoticeLoadErrorView extends StatelessWidget {
  const _NoticeLoadErrorView({
    required this.statusCode,
    required this.onRetry,
    required this.onBack,
  });

  final int? statusCode;
  final VoidCallback onRetry;
  final VoidCallback onBack;

  String _message(BuildContext context) {
    final copy = context.t.notice.detail.loadError;
    return switch (statusCode) {
      404 => copy.notFound,
      403 => copy.forbidden,
      _ => copy.failed,
    };
  }

  bool get _canRetry => statusCode != 404 && statusCode != 403;

  @override
  Widget build(BuildContext context) {
    final message = _message(context);
    final goBackLabel = context.t.notice.detail.loadError.goBack;
    final retryLabel = context.t.v5.retry;

    if (UiMode.useV5) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 50,
                child: Padding(
                  padding: const EdgeInsets.only(left: 12, right: 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      identifier: 'back',
                      button: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onBack,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Assets.icons.v5.back.svg(width: 24, height: 24),
                            Text(
                              context.t.notice.detail.back,
                              style: V5.label14,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          Text(
                            message,
                            textAlign: TextAlign.center,
                            style: V5.body15.copyWith(color: V5.gray600),
                          ),
                          const SizedBox(height: 8),
                          if (_canRetry) ...[
                            V5Button(label: retryLabel, onPressed: onRetry),
                            V5Button(
                              label: goBackLabel,
                              style: V5ButtonStyle.outline,
                              onPressed: onBack,
                            ),
                          ] else
                            V5Button(label: goBackLabel, onPressed: onBack),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Palette.white,
      appBar: ZiggleAppBar.compact(
        backLabel: context.t.notice.detail.back,
        from: PageSource.detail,
        title: Text(context.t.notice.detail.title),
        backgroundColor: Palette.white,
      ),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      color: Palette.grayText,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_canRetry) ...[
                    ZiggleButton.cta(
                      onPressed: onRetry,
                      child: Text(retryLabel),
                    ),
                    ZiggleButton.cta(
                      emphasize: false,
                      onPressed: onBack,
                      child: Text(goBackLabel),
                    ),
                  ] else
                    ZiggleButton.cta(
                      onPressed: onBack,
                      child: Text(goBackLabel),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
