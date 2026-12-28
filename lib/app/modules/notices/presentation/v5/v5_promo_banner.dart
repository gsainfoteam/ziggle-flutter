import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hive_ce/hive.dart';
import 'package:injectable/injectable.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:ziggle/app/di/locator.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_haptics.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_style.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_toast.dart';
import 'package:ziggle/app/modules/common/presentation/widgets/ziggle_pressable.dart';
import 'package:ziggle/app/modules/core/data/models/analytics_event.dart';
import 'package:ziggle/app/modules/core/domain/enums/event_type.dart';
import 'package:ziggle/app/modules/core/domain/repositories/analytics_repository.dart';
import 'package:ziggle/gen/assets.gen.dart';
import 'package:ziggle/gen/strings.g.dart';

enum V5PromoService {
  potg('potg', 'https://pot-g.gistory.me'),
  bbosong('bbosong', 'https://bbosong.gistory.me');

  const V5PromoService(this.code, this.url);
  final String code;
  final String url;
}

/// Persists the alternating Pot-G / Bbosong detail banner counter on device.
@singleton
class V5PromoRepository {
  V5PromoRepository() : _inMemory = false;

  @visibleForTesting
  V5PromoRepository.inMemory({int initialCount = 0})
    : _inMemory = true,
      _memoryCount = initialCount;

  static const _boxName = '_ziggle_v5_promo';
  static const _countKey = 'next_index';

  final bool _inMemory;
  Box<int>? _box;
  int _memoryCount = 0;

  @PostConstruct(preResolve: true)
  Future<void> init() async {
    if (_inMemory) return;
    _box = await Hive.openBox<int>(_boxName);
    _memoryCount = _box?.get(_countKey) ?? 0;
  }

  /// Returns the next service in alternating order and advances the counter.
  V5PromoService takeNextService() {
    final index = _memoryCount;
    _memoryCount = index + 1;
    if (!_inMemory && _box != null && _box!.isOpen) {
      unawaited(_box!.put(_countKey, _memoryCount));
    }
    return V5PromoService.values[index % V5PromoService.values.length];
  }
}

/// Light-theme Infoteam promo banner (Pot-G / Bbosong) rendered at the bottom
/// of `V5DetailContent`.
///
/// Logs `view_v5_promo_banner_impression` once when at least half of the banner
/// becomes visible inside the viewport, and `click_v5_promo_banner_click` on
/// tap before opening the service URL in an external browser.
class V5PromoBanner extends StatefulWidget {
  const V5PromoBanner({
    super.key,
    required this.service,
    required this.noticeId,
    this.scrollController,
    @visibleForTesting this.onLaunchUrl,
  });

  final V5PromoService service;
  final int noticeId;
  final ScrollController? scrollController;
  final Future<bool> Function(String url)? onLaunchUrl;

  static int _fallbackCounter = 0;

  /// Picks the next alternating service using [V5PromoRepository] when
  /// registered, or an in-memory fallback counter in isolated widget tests.
  static V5PromoService nextService() {
    final repo = sl.maybeGet<V5PromoRepository>();
    if (repo != null) return repo.takeNextService();
    final index = _fallbackCounter++;
    return V5PromoService.values[index % V5PromoService.values.length];
  }

  @visibleForTesting
  static void resetFallbackCounter() => _fallbackCounter = 0;

  @override
  State<V5PromoBanner> createState() => _V5PromoBannerState();
}

class _V5PromoBannerState extends State<V5PromoBanner> {
  static const _potgBg = Color(0xFFEDF5E4);
  static const _potgAccent = Color(0xFF356D01);
  static const _bbosongBg = Color(0xFFE4F7FD);
  static const _bbosongAccent = Color(0xFF0F6F96);

  ScrollableState? _scrollable;
  ScrollPosition? _innerPosition;
  ModalRoute<dynamic>? _route;
  Animation<double>? _routeAnimation;
  Size _screenSize = Size.zero;
  bool _impressionLogged = false;
  bool _checkScheduled = false;

  @override
  void initState() {
    super.initState();
    widget.scrollController?.addListener(_scheduleVisibilityCheck);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _screenSize = MediaQuery.sizeOf(context);
    if (!_impressionLogged) {
      _scrollable = Scrollable.maybeOf(context);
      final position = _scrollable?.position;
      if (_innerPosition != position) {
        _innerPosition?.removeListener(_scheduleVisibilityCheck);
        _innerPosition = position;
        _innerPosition?.addListener(_scheduleVisibilityCheck);
      }
      _route = ModalRoute.of(context);
      final routeAnimation = _route?.animation;
      if (_routeAnimation != routeAnimation) {
        _routeAnimation?.removeStatusListener(_onRouteAnimationStatus);
        _routeAnimation = routeAnimation;
        // Always listen even if status is currently `completed`: ModalRoute
        // swaps its ProxyAnimation to kAlwaysCompleteAnimation during the
        // initial hero pre-flight build before switching to `forward`.
        _routeAnimation?.addStatusListener(_onRouteAnimationStatus);
      }
      _scheduleVisibilityCheck();
    }
  }

  void _onRouteAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _scheduleVisibilityCheck();
    }
  }

  @override
  void didUpdateWidget(covariant V5PromoBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController?.removeListener(_scheduleVisibilityCheck);
      if (!_impressionLogged) {
        widget.scrollController?.addListener(_scheduleVisibilityCheck);
      }
    }
    if (!_impressionLogged) {
      _scheduleVisibilityCheck();
    }
  }

  void _detachScrollListeners() {
    widget.scrollController?.removeListener(_scheduleVisibilityCheck);
    _innerPosition?.removeListener(_scheduleVisibilityCheck);
    _innerPosition = null;
    _routeAnimation?.removeStatusListener(_onRouteAnimationStatus);
    _routeAnimation = null;
    _route = null;
    _scrollable = null;
  }

  void _scheduleVisibilityCheck() {
    if (_impressionLogged || _checkScheduled || !mounted) return;
    _checkScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkScheduled = false;
      _checkVisibility();
    });
  }

  void _checkVisibility() {
    if (_impressionLogged || !mounted) return;
    if (_route != null && (_route!.offstage || !_route!.isCurrent)) {
      return;
    }
    if (_routeAnimation != null &&
        _routeAnimation!.status != AnimationStatus.completed) {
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
    final scrollableRender = _scrollable?.context.findRenderObject();
    if (scrollableRender is RenderBox &&
        scrollableRender.hasSize &&
        scrollableRender.attached) {
      viewport = viewport.intersect(
        scrollableRender.localToGlobal(Offset.zero) & scrollableRender.size,
      );
    }
    final visible = rect.intersect(viewport);
    if (visible.width < renderObject.size.width * 0.5 ||
        visible.height < renderObject.size.height * 0.5) {
      return;
    }

    _impressionLogged = true;
    _detachScrollListeners();
    sl.maybeGet<AnalyticsRepository>()?.logEvent(
      EventType.view,
      AnalyticsEvent.v5PromoBannerImpression(
        service: widget.service.code,
        noticeId: widget.noticeId,
      ),
    );
  }

  Future<void> _onTap() async {
    V5Haptics.selection();
    sl.maybeGet<AnalyticsRepository>()?.logEvent(
      EventType.click,
      AnalyticsEvent.v5PromoBannerClick(
        service: widget.service.code,
        noticeId: widget.noticeId,
      ),
    );
    var opened = false;
    try {
      final launch =
          widget.onLaunchUrl ??
          (url) => launchUrlString(url, mode: LaunchMode.externalApplication);
      opened = await launch(widget.service.url);
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      V5Toast.show(context, message: context.t.v5.linkOpenFailed);
    }
  }

  @override
  void dispose() {
    _detachScrollListeners();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isPotg = widget.service == V5PromoService.potg;
    final copy = context.t.v5.promo;
    final serviceName = isPotg ? copy.potgName : copy.bbosongName;
    final title = isPotg ? copy.potgTitle : copy.bbosongTitle;
    final description = isPotg ? copy.potgDesc : copy.bbosongDesc;
    final bgColor = isPotg ? _potgBg : _bbosongBg;
    final accentColor = isPotg ? _potgAccent : _bbosongAccent;
    // Reserve artwork width + 8pt gap so narrow screens ellipsize before art.
    final rightPadding = isPotg ? 114.0 : 117.0;

    return Semantics(
      identifier: 'v5.promo.${widget.service.code}',
      button: true,
      label: '$serviceName $title $description',
      child: NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          _scheduleVisibilityCheck();
          return false;
        },
        child: SizeChangedLayoutNotifier(
          child: ZigglePressable(
            onPressed: _onTap,
            haptic: false,
            behavior: HitTestBehavior.opaque,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 96),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: ColoredBox(
                  color: bgColor,
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      if (isPotg)
                        Positioned(
                          right: 20,
                          top: 16,
                          width: 86,
                          height: 100.62,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: Assets.images.v5.promo.potgFace.svg(
                                  width: 86,
                                  height: 100.62,
                                  fit: BoxFit.fill,
                                ),
                              ),
                              Positioned(
                                left: 0,
                                top: 0,
                                width: 86,
                                height: 100.5,
                                child: Assets.images.v5.promo.potgCharacter
                                    .image(
                                      width: 86,
                                      height: 100.5,
                                      fit: BoxFit.cover,
                                    ),
                              ),
                            ],
                          ),
                        )
                      else
                        Positioned(
                          right: 17,
                          top: 10,
                          width: 92,
                          height: 92,
                          child: Assets.images.v5.promo.bbosongLogo.svg(
                            width: 92,
                            height: 92,
                            fit: BoxFit.contain,
                          ),
                        ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          18,
                          13.75,
                          rightPadding,
                          13.25,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            Text(
                              serviceName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: V5.label14Bold.copyWith(
                                color: accentColor,
                                height: 1.5,
                                letterSpacing: -0.14,
                              ),
                            ),
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: V5.label16Semi.copyWith(
                                fontWeight: FontWeight.w700,
                                color: V5.gray900,
                                height: 1.5,
                                letterSpacing: -0.16,
                              ),
                            ),
                            Text(
                              description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: V5.caption13.copyWith(
                                color: V5.gray600,
                                height: 1.5,
                                letterSpacing: -0.13,
                              ),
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
        ),
      ),
    );
  }
}
