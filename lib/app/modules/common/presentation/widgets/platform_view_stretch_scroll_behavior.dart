// The stretch indicator below is adapted from Flutter's
// StretchingOverscrollIndicator (packages/flutter/lib/src/widgets/
// overscroll_indicator.dart, Flutter 3.50), BSD-style license.

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// A [MaterialScrollBehavior] whose Android stretch overscroll also moves
/// platform views (such as the notice body WebView).
///
/// On Impeller, Flutter's [StretchingOverscrollIndicator] draws the stretch
/// with an `ImageFilter.shader`, and the engine cannot apply an image filter
/// to a platform view, so the WebView stays put while everything around it
/// stretches. This behavior swaps in an indicator that stretches with a plain
/// [Transform] matrix instead, which hybrid composition does apply to
/// platform views.
class PlatformViewStretchScrollBehavior extends MaterialScrollBehavior {
  const PlatformViewStretchScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final indicator = super.buildOverscrollIndicator(context, child, details);
    if (indicator is! StretchingOverscrollIndicator) return indicator;
    return _TransformStretchingOverscrollIndicator(
      axisDirection: indicator.axisDirection,
      notificationPredicate: indicator.notificationPredicate,
      clipBehavior: indicator.clipBehavior,
      child: indicator.child,
    );
  }
}

class _TransformStretchingOverscrollIndicator extends StatefulWidget {
  const _TransformStretchingOverscrollIndicator({
    required this.axisDirection,
    required this.notificationPredicate,
    required this.clipBehavior,
    this.child,
  });

  final AxisDirection axisDirection;
  final ScrollNotificationPredicate notificationPredicate;
  final Clip clipBehavior;
  final Widget? child;

  Axis get axis => axisDirectionToAxis(axisDirection);

  @override
  State<_TransformStretchingOverscrollIndicator> createState() =>
      _TransformStretchingOverscrollIndicatorState();
}

class _TransformStretchingOverscrollIndicatorState
    extends State<_TransformStretchingOverscrollIndicator>
    with TickerProviderStateMixin {
  late final _StretchController _stretchController = _StretchController(
    vsync: this,
  );
  ScrollNotification? _lastNotification;
  OverscrollNotification? _lastOverscrollNotification;
  double _totalOverscroll = 0.0;
  bool _accepted = true;

  bool _handleScrollNotification(ScrollNotification notification) {
    if (!widget.notificationPredicate(notification)) return false;
    if (notification.metrics.axis != widget.axis) return false;

    if (notification is ScrollStartNotification) {
      _accepted = true;
      _totalOverscroll = 0.0;
    } else if (notification is OverscrollNotification) {
      _lastOverscrollNotification = notification;
      if (_lastNotification is! OverscrollNotification) {
        final confirmationNotification = OverscrollIndicatorNotification(
          leading: notification.overscroll < 0.0,
        );
        confirmationNotification.dispatch(context);
        // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
        _accepted = confirmationNotification.accepted;
      }

      if (_accepted) {
        _totalOverscroll += notification.overscroll;
        if (notification.velocity != 0.0) {
          _stretchController.absorbImpact(notification.velocity);
        } else if (notification.dragDetails != null) {
          final viewportDimension = notification.metrics.viewportDimension;
          final distanceForPull = _totalOverscroll / viewportDimension;
          _stretchController.pull(clampDouble(distanceForPull, -1.0, 1.0));
        }
      }
    } else if (notification is ScrollEndNotification) {
      var velocity = switch (widget.axis) {
        Axis.vertical =>
          notification.dragDetails?.velocity.pixelsPerSecond.dy ?? 0.0,
        Axis.horizontal =>
          notification.dragDetails?.velocity.pixelsPerSecond.dx ?? 0.0,
      };
      if (notification.metrics.axisDirection == AxisDirection.left ||
          notification.metrics.axisDirection == AxisDirection.up) {
        velocity = -velocity;
      }
      _totalOverscroll = 0.0;
      if (_accepted) _stretchController.scrollEnd(velocity);
    } else if (notification is ScrollUpdateNotification) {
      _totalOverscroll = 0.0;
      _stretchController.scrollEnd(0.0);
    }
    _lastNotification = notification;
    return false;
  }

  @override
  void dispose() {
    _stretchController.dispose();
    super.dispose();
  }

  AlignmentGeometry _alignment(double overscroll) {
    final isForward = overscroll > 0;
    return switch (widget.axis) {
      Axis.vertical =>
        isForward
            ? AlignmentDirectional.topCenter
            : AlignmentDirectional.bottomCenter,
      Axis.horizontal =>
        isForward
            ? AlignmentDirectional.centerStart
            : AlignmentDirectional.centerEnd,
    };
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _handleScrollNotification,
      child: AnimatedBuilder(
        animation: _stretchController,
        builder: (context, child) {
          final stretch = _stretchController.overscroll;
          final mainAxisSize = switch (widget.axis) {
            Axis.horizontal => MediaQuery.widthOf(context),
            Axis.vertical => MediaQuery.heightOf(context),
          };
          final viewportDimension =
              _lastOverscrollNotification?.metrics.viewportDimension ??
              mainAxisSize;

          var overscroll = -stretch;
          if (widget.axisDirection == AxisDirection.up ||
              widget.axisDirection == AxisDirection.left) {
            overscroll = -overscroll;
          }

          final x = widget.axis == Axis.horizontal ? 1 + overscroll.abs() : 1.0;
          final y = widget.axis == Axis.vertical ? 1 + overscroll.abs() : 1.0;

          return ClipRect(
            clipBehavior: stretch != 0.0 && viewportDimension != mainAxisSize
                ? widget.clipBehavior
                : Clip.none,
            // No filterQuality: that would turn the transform into an image
            // filter layer, which platform views ignore.
            child: Transform(
              alignment: _alignment(overscroll),
              transform: Matrix4.diagonal3Values(x, y, 1.0),
              child: child,
            ),
          );
        },
        child: widget.child ?? const SizedBox.shrink(),
      ),
    );
  }
}

class _StretchController extends Listenable {
  _StretchController({required this.vsync});

  final TickerProvider vsync;
  AnimationController? _controller;

  final ValueNotifier<double> _overscrollNotifier = ValueNotifier<double>(0.0);
  double get overscroll => _overscrollNotifier.value;
  set overscroll(double newValue) {
    _overscrollNotifier.value = clampDouble(
      newValue,
      minOverscroll,
      maxOverscroll,
    );
  }

  double _interruptedOverscroll = 0.0;

  // Constants from Android, as in Flutter's StretchingOverscrollIndicator.
  static const double _exponentialScalar = math.e / 0.33;
  static const double _stretchIntensity = 0.016;
  static const double minOverscroll = -1.0;
  static const double maxOverscroll = 1.0;
  static const double _flingVelocityFriction = 1 / 6000;
  static const double _absorbImpactVelocityFriction = 1 / 3000;
  static const double _maxFlingVelocity = 0.5;
  static const double _maxAbsorbImpactVelocity = 1.25;
  static const double kNaturalFrequency = 24.657;
  static const double kDampingRatio = 0.98;
  static const double kTimeCorrectionFactor = 0.8;
  static const double kStiffness = kNaturalFrequency * kNaturalFrequency;

  static final SpringDescription _kStretchSpringDescription =
      SpringDescription.withDampingRatio(
        mass: 1,
        stiffness: kStiffness * kTimeCorrectionFactor * kTimeCorrectionFactor,
        ratio: kDampingRatio,
      );

  @override
  void addListener(VoidCallback listener) =>
      _overscrollNotifier.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _overscrollNotifier.removeListener(listener);

  SpringSimulation _createStretchSimulation(double velocity) =>
      SpringSimulation(
        _kStretchSpringDescription,
        overscroll,
        0.0,
        velocity * kTimeCorrectionFactor,
      );

  void absorbImpact(double velocity) {
    if (velocity == 0.0) return;
    final scaledVelocity = clampDouble(
      velocity * _absorbImpactVelocityFriction,
      -_maxAbsorbImpactVelocity,
      _maxAbsorbImpactVelocity,
    );
    animate(_createStretchSimulation(scaledVelocity));
  }

  void scrollEnd(double velocity) {
    if (velocity == 0.0 && overscroll == 0.0) return;
    final scaledVelocity = clampDouble(
      -(velocity * _flingVelocityFriction),
      -_maxFlingVelocity,
      _maxFlingVelocity,
    );
    if (_controller == null) animate(_createStretchSimulation(scaledVelocity));
  }

  void animate(Simulation simulation) {
    final controller = AnimationController.unbounded(vsync: vsync)
      ..addListener(() => overscroll = _controller?.value ?? 0.0);
    controller.animateWith(simulation).whenComplete(() {
      if (_controller == controller) {
        overscroll = 0.0;
        _interruptedOverscroll = 0.0;
        controller.dispose();
        _controller = null;
      }
    });
    _controller?.dispose();
    _controller = controller;
  }

  void pull(double normalizedOverscroll) {
    if (_controller != null) {
      _interruptedOverscroll = _controller!.value;
      _controller!.dispose();
      _controller = null;
    }
    final absDistance = normalizedOverscroll.abs();
    final linearIntensity = _stretchIntensity * absDistance;
    final exponentialIntensity =
        _stretchIntensity * (1 - math.exp(-absDistance * _exponentialScalar));
    overscroll =
        normalizedOverscroll.sign * (linearIntensity + exponentialIntensity) +
        _interruptedOverscroll;
  }

  void dispose() {
    _controller?.dispose();
    _controller = null;
    _overscrollNotifier.dispose();
  }
}
