import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:ziggle/app/modules/common/presentation/v5/ui_mode.dart';
import 'package:ziggle/app/modules/common/presentation/v5/v5_lottie.dart';
import 'package:ziggle/app/values/palette.dart';
import 'package:ziggle/gen/strings.g.dart';

const _padding = EdgeInsets.all(5);
const _thumbPadding = EdgeInsets.symmetric(horizontal: 10, vertical: 5);
const _gap = 2;

class LanguageToggle extends StatefulWidget {
  const LanguageToggle({
    super.key,
    required this.onToggle,
    required this.value,
    this.loading = false,
    this.disabled = false,
    this.activeColor = Palette.primary,
    this.inactiveColor = Palette.gray,
    this.trackColor = Palette.grayMedium,
    this.thumbColor = Palette.white,
  });

  final ValueChanged<bool> onToggle;
  final bool value;
  final bool loading;
  final bool disabled;
  final Color activeColor;
  final Color inactiveColor;
  final Color trackColor;
  final Color thumbColor;

  @override
  State<LanguageToggle> createState() => _LanguageToggleState();
}

class _LanguageToggleState extends State<LanguageToggle>
    with SingleTickerProviderStateMixin {
  late final _animationController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 100),
    value: widget.value ? 1 : 0,
  );
  late final _position = CurvedAnimation(
    curve: Curves.easeIn,
    reverseCurve: Curves.easeOut,
    parent: _animationController,
  );

  void _handleSwitch() {
    if (widget.disabled || widget.loading) return;
    widget.onToggle(!widget.value);
  }

  @override
  void didUpdateWidget(covariant LanguageToggle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value) {
      _animationController.forward();
    } else {
      _animationController.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = !widget.disabled && !widget.loading;
    final toggle = Semantics(
      button: true,
      label: context.t.v5.a11y.languageToggle,
      value: widget.value ? 'English' : '한국어',
      enabled: enabled,
      onTap: enabled ? _handleSwitch : null,
      child: GestureDetector(
        onTap: _handleSwitch,
        child: AnimatedOpacity(
          opacity: widget.loading ? 0.65 : 1,
          duration: const Duration(milliseconds: 150),
          child: AnimatedBuilder(
            animation: _position,
            builder: (context, _) => _Toggle(
              activeColor: widget.activeColor,
              inactiveColor: widget.inactiveColor,
              trackColor: widget.trackColor,
              thumbColor: widget.thumbColor,
              position: _position.value,
            ),
          ),
        ),
      ),
    );
    if (!widget.loading) return toggle;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        toggle,
        if (UiMode.useV5)
          const V5LoadingIndicator(size: 22)
        else
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator.adaptive(strokeWidth: 2),
          ),
      ],
    );
  }
}

class _Toggle extends SingleChildRenderObjectWidget {
  final Color activeColor;
  final Color inactiveColor;
  final Color trackColor;
  final Color thumbColor;
  final double position;

  const _Toggle({
    required this.activeColor,
    required this.inactiveColor,
    required this.trackColor,
    required this.thumbColor,
    required this.position,
  });

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _ToggleRenderBox renderObject,
  ) {
    renderObject
      ..activeColor = activeColor
      ..inactiveColor = inactiveColor
      ..trackColor = trackColor
      ..thumbColor = thumbColor
      ..position = position
      ..fontFamily = DefaultTextStyle.of(context).style.fontFamily;
  }

  @override
  RenderObject createRenderObject(BuildContext context) => _ToggleRenderBox(
    activeColor,
    inactiveColor,
    trackColor,
    thumbColor,
    position,
    DefaultTextStyle.of(context).style.fontFamily,
  );
}

class _ToggleRenderBox extends RenderShiftedBox {
  Color get activeColor => _activeColor;
  Color _activeColor;
  set activeColor(Color value) {
    _activeColor = value;
    markNeedsPaint();
  }

  Color get inactiveColor => _inactiveColor;
  Color _inactiveColor;
  set inactiveColor(Color value) {
    _inactiveColor = value;
    markNeedsPaint();
  }

  Color get trackColor => _trackColor;
  Color _trackColor;
  set trackColor(Color value) {
    _trackColor = value;
    markNeedsPaint();
  }

  Color get thumbColor => _thumbColor;
  Color _thumbColor;
  set thumbColor(Color value) {
    _thumbColor = value;
    markNeedsPaint();
  }

  double get position => _position;
  double _position;
  set position(double value) {
    _position = value;
    markNeedsPaint();
  }

  String? get fontFamily => _fontFamily;
  String? _fontFamily;
  set fontFamily(String? value) {
    if (_fontFamily == value) return;
    _fontFamily = value;
    _englishPainter.text = _makeTextSpan('English', inactiveColor);
    _koreanPainter.text = _makeTextSpan('한국어', inactiveColor);
    markNeedsLayout();
  }

  TextSpan _makeTextSpan(String text, Color color) => TextSpan(
    text: text,
    style: TextStyle(
      fontFamily: _fontFamily,
      color: color,
      fontSize: 16,
      leadingDistribution: TextLeadingDistribution.even,
      height: 1,
    ),
  );

  TextPainter _makeTextPainter(String text, Color color) => TextPainter(
    text: _makeTextSpan(text, color),
    textDirection: TextDirection.ltr,
  );

  late final _englishPainter = _makeTextPainter('English', inactiveColor);
  late final _koreanPainter = _makeTextPainter('한국어', inactiveColor);

  _ToggleRenderBox(
    this._activeColor,
    this._inactiveColor,
    this._trackColor,
    this._thumbColor,
    this._position,
    this._fontFamily,
  ) : super(null);

  void _paintTrack(Canvas canvas, Rect rect) {
    final trackRRect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.shortestSide / 2),
    );
    canvas.drawRRect(trackRRect, Paint()..color = trackColor);
    _koreanPainter.paint(
      canvas,
      Alignment.centerLeft
              .withinRect((_padding + _thumbPadding).deflateRect(rect)) -
          Offset(0, _koreanPainter.height / 2),
    );
    _englishPainter.paint(
      canvas,
      Alignment.centerRight
              .withinRect((_padding + _thumbPadding).deflateRect(rect)) -
          Offset(_englishPainter.width, _englishPainter.height / 2),
    );
  }

  void _paintThumb(Canvas canvas, Rect rect) {
    final koreanRect = Alignment.centerLeft
        .inscribe(_thumbPadding.inflateSize(_koreanPainter.size), rect);
    final englishRect = Alignment.centerRight
        .inscribe(_thumbPadding.inflateSize(_englishPainter.size), rect);
    final trackRRect = RRect.fromRectAndRadius(
      Rect.lerp(koreanRect, englishRect, position)!,
      Radius.circular(rect.shortestSide / 2),
    );
    canvas.drawRRect(trackRRect, Paint()..color = thumbColor);
    canvas.saveLayer(
      rect,
      Paint()..colorFilter = ColorFilter.mode(activeColor, BlendMode.srcIn),
    );
    canvas.clipRRect(trackRRect);
    _koreanPainter.paint(
      canvas,
      Alignment.centerLeft.withinRect(_thumbPadding.deflateRect(rect)) -
          Offset(0, _koreanPainter.height / 2),
    );
    _englishPainter.paint(
      canvas,
      Alignment.centerRight.withinRect(_thumbPadding.deflateRect(rect)) -
          Offset(_englishPainter.width, _englishPainter.height / 2),
    );
    canvas.restore();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _paintTrack(context.canvas, offset & size);
    _paintThumb(
      context.canvas,
      (offset + _padding.topLeft) & _padding.deflateSize(size),
    );
  }

  @override
  void performLayout() {
    _englishPainter.layout();
    _koreanPainter.layout();
    size = Size(
      _koreanPainter.width +
          _gap +
          _englishPainter.width +
          _padding.horizontal +
          _thumbPadding.horizontal * 2,
      max(_englishPainter.height, _koreanPainter.height) +
          _thumbPadding.vertical +
          _padding.vertical,
    );
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    return RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.shortestSide / 2),
    ).contains(position);
  }
}
