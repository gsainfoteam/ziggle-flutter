import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/domain/v5_survey_config.dart';
import 'package:ziggle/app/modules/common/presentation/v5/ui_mode.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_flame_icon.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_haptics.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_survey_sheet.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/event_type.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/app/modules/user/data/repositories/v5_survey_repository.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

/// Listens to [V5SurveyRepository] and renders the eligible feedback banner
/// at the top of `V5FeedPage`'s 'All' tab.
///
/// Logs `view_survey_banner` once per distinct `(survey, showCount)` exposure
/// rather than on every widget rebuild.
class V5SurveyBannerSlot extends StatefulWidget {
  const V5SurveyBannerSlot({
    super.key,
    this.occludedTop = 0,
    this.occludedTopListenable,
  });

  final double occludedTop;
  final ValueListenable<double>? occludedTopListenable;

  @override
  State<V5SurveyBannerSlot> createState() => _V5SurveyBannerSlotState();
}

class _V5SurveyBannerSlotState extends State<V5SurveyBannerSlot> {
  ModalRoute<dynamic>? _route;
  Animation<double>? _routeAnimation;
  Animation<double>? _secondaryRouteAnimation;
  ScrollableState? _scrollable;
  ScrollPosition? _position;
  Size _screenSize = Size.zero;
  bool _tabVisible = true;
  bool _checkScheduled = false;
  (V5SurveyRepository, V5SurveyType, int)? _pendingExposure;

  @override
  void initState() {
    super.initState();
    widget.occludedTopListenable?.addListener(_scheduleVisibilityCheck);
  }

  @override
  void didUpdateWidget(V5SurveyBannerSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.occludedTopListenable != widget.occludedTopListenable) {
      oldWidget.occludedTopListenable?.removeListener(_scheduleVisibilityCheck);
      widget.occludedTopListenable?.addListener(_scheduleVisibilityCheck);
      _scheduleVisibilityCheck();
    } else if (oldWidget.occludedTop != widget.occludedTop) {
      _scheduleVisibilityCheck();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _screenSize = MediaQuery.sizeOf(context);
    // Inactive tabs stay laid out at the same place in the tab stack.
    _tabVisible = Visibility.of(context);
    _scrollable = Scrollable.maybeOf(context);
    final position = _scrollable?.position;
    if (_position != position) {
      _position?.removeListener(_scheduleVisibilityCheck);
      _position = position?..addListener(_scheduleVisibilityCheck);
    }
    _route = ModalRoute.of(context);
    final routeAnimation = _route?.animation;
    if (_routeAnimation != routeAnimation) {
      _routeAnimation?.removeStatusListener(_onRouteAnimationStatus);
      _routeAnimation = routeAnimation;
      _routeAnimation?.addStatusListener(_onRouteAnimationStatus);
    }
    final secondaryRouteAnimation = _route?.secondaryAnimation;
    if (_secondaryRouteAnimation != secondaryRouteAnimation) {
      _secondaryRouteAnimation?.removeStatusListener(
        _onSecondaryRouteAnimationStatus,
      );
      _secondaryRouteAnimation = secondaryRouteAnimation;
      _secondaryRouteAnimation?.addStatusListener(
        _onSecondaryRouteAnimationStatus,
      );
    }
    _scheduleVisibilityCheck();
  }

  void _onRouteAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _scheduleVisibilityCheck();
    }
  }

  void _onSecondaryRouteAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed) {
      _scheduleVisibilityCheck();
    }
  }

  void _scheduleVisibilityCheck() {
    if (_pendingExposure == null || _checkScheduled || !mounted) return;
    _checkScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkScheduled = false;
      _logExposureIfVisible();
    });
  }

  void _logExposureIfVisible() {
    if (!mounted) return;
    final pending = _pendingExposure;
    if (pending == null || !_tabVisible) return;
    if (_route != null && (_route!.offstage || !_route!.isCurrent)) return;
    if (_routeAnimation != null &&
        _routeAnimation!.status != AnimationStatus.completed) {
      return;
    }
    if (_secondaryRouteAnimation != null &&
        _secondaryRouteAnimation!.status != AnimationStatus.dismissed) {
      return;
    }
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.hasSize ||
        !renderObject.attached) {
      return;
    }
    final rect = renderObject.localToGlobal(Offset.zero) & renderObject.size;
    var viewport = Offset.zero & _screenSize;
    if (_scrollable?.context.findRenderObject() case final RenderBox box
        when box.hasSize && box.attached) {
      final scrollRect = box.localToGlobal(Offset.zero) & box.size;
      final occludedTop =
          widget.occludedTopListenable?.value ?? widget.occludedTop;
      viewport = viewport.intersect(
        Rect.fromLTRB(
          scrollRect.left,
          scrollRect.top + occludedTop,
          scrollRect.right,
          scrollRect.bottom,
        ),
      );
    }
    final visible = rect.intersect(viewport);
    if (visible.width < rect.width * 0.5 ||
        visible.height < rect.height * 0.5) {
      return;
    }
    _pendingExposure = null;

    final (repo, survey, showCount) = pending;
    if (!repo.claimBannerExposure(survey, showCount)) return;
    sl.maybeGet<AnalyticsRepository>()?.logEvent(
      EventType.view,
      AnalyticsEvent.surveyBanner(survey: survey.code, showCount: showCount),
    );
  }

  @override
  void dispose() {
    widget.occludedTopListenable?.removeListener(_scheduleVisibilityCheck);
    _position?.removeListener(_scheduleVisibilityCheck);
    _routeAnimation?.removeStatusListener(_onRouteAnimationStatus);
    _secondaryRouteAnimation?.removeStatusListener(
      _onSecondaryRouteAnimationStatus,
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = sl.maybeGet<V5SurveyRepository>();
    if (repo == null) return const SizedBox.shrink();

    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final survey = repo.activeBanner(useV5: UiMode.useV5);
        if (survey == null) {
          _pendingExposure = null;
          return const SizedBox.shrink();
        }
        final showCount = repo.bannerShowCount(survey);
        _pendingExposure = (repo, survey, showCount);
        _scheduleVisibilityCheck();

        final bannerText = context.t.v5.survey.banner;
        final isWrite = survey == V5SurveyType.write;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: V5SurveyBanner(
            title: isWrite ? bannerText.writeTitle : bannerText.homeTitle,
            description: isWrite ? bannerText.writeDesc : bannerText.homeDesc,
            dismissLabel: context.t.v5.survey.close,
            onTap: () {
              V5Haptics.selection();
              unawaited(
                showV5FeedbackSurveySheet(
                  context,
                  survey: survey,
                  entry: V5SurveyEntry.banner,
                ),
              );
            },
            onDismiss: () {
              V5Haptics.selection();
              sl.maybeGet<AnalyticsRepository>()?.logEvent(
                EventType.click,
                AnalyticsEvent.surveyBannerDismiss(
                  survey: survey.code,
                  showCount: showCount,
                ),
              );
              unawaited(repo.recordBannerDismissed(survey).catchError((_) {}));
            },
          ),
        );
      },
    );
  }
}

class V5SurveyBanner extends StatelessWidget {
  const V5SurveyBanner({
    super.key,
    required this.title,
    required this.description,
    required this.dismissLabel,
    required this.onTap,
    required this.onDismiss,
  });

  final String title;
  final String description;
  final String dismissLabel;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 66),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: V5.orange50,
          borderRadius: BorderRadius.circular(15),
        ),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                label: '$title $description',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
                    child: Row(
                      spacing: 12,
                      children: [
                        const V5FlameIcon(active: true, size: 30),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 2,
                            children: [
                              Text(
                                title,
                                style: V5.button15.copyWith(height: 1.35),
                              ),
                              Text(
                                description,
                                style: V5.caption12.copyWith(color: V5.gray600),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Semantics(
              button: true,
              label: dismissLabel,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onDismiss,
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Assets.icons.v5.close.svg(
                        width: 16,
                        height: 16,
                        colorFilter: const ColorFilter.mode(
                          V5.gray500,
                          BlendMode.srcIn,
                        ),
                      ),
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
}
