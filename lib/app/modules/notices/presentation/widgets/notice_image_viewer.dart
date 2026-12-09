import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Hero tag shared by a notice image and the same image in
/// [NoticeImageViewer], so the image flies between them.
class NoticeImageHeroTag {
  const NoticeImageHeroTag(this.image);

  final ImageProvider image;

  @override
  bool operator ==(Object other) =>
      other is NoticeImageHeroTag && other.image == image;

  @override
  int get hashCode => image.hashCode;
}

/// [image]를 화면 너비에 맞는 해상도로만 디코딩하는 provider.
///
/// 공지 사진은 보통 수천 px이라서 원본으로 디코딩하면 이미지 하나가 수십 MB를
/// 차지하고, 상세 화면을 스크롤할 때마다 큰 텍스처를 줄여 그려야 한다. 상세
/// 화면은 이 크기로 그리고, 원본은 뷰어에서 확대할 때만 디코딩한다. 뷰어도
/// 원본이 준비될 때까지 같은 크기의 이미지를 보여 주므로, 두 곳이 같은 캐시
/// 항목을 쓰도록 크기를 화면 너비 하나로 맞춘다.
ImageProvider noticeImagePreview(BuildContext context, ImageProvider image) =>
    ResizeImage(
      image,
      width:
          (MediaQuery.sizeOf(context).width *
                  MediaQuery.devicePixelRatioOf(context))
              .ceil(),
    );

/// Shows notice images full screen, where they can be zoomed with two
/// fingers or a double tap and swiped through left and right. Dragging an
/// image that is not zoomed up or down closes the viewer.
class NoticeImageViewer extends StatefulWidget {
  const NoticeImageViewer({
    super.key,
    required this.images,
    this.initialIndex = 0,
  });

  final List<ImageProvider> images;
  final int initialIndex;

  /// Pushes the viewer above every route, including the tab shell.
  static Future<void> show(
    BuildContext context, {
    required List<ImageProvider> images,
    int initialIndex = 0,
  }) {
    return Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.transparent,
        transitionDuration: const Duration(milliseconds: 250),
        reverseTransitionDuration: const Duration(milliseconds: 250),
        pageBuilder: (context, animation, secondaryAnimation) =>
            NoticeImageViewer(images: images, initialIndex: initialIndex),
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  State<NoticeImageViewer> createState() => _NoticeImageViewerState();
}

class _NoticeImageViewerState extends State<NoticeImageViewer> {
  /// How far an image has to be dragged vertically before letting go closes
  /// the viewer.
  static const _dismissDistance = 120.0;

  late final PageController _pageController = PageController(
    initialPage: widget.initialIndex,
  );
  late int _index = widget.initialIndex;
  bool _zoomed = false;
  bool _showsChrome = true;
  double _dragOffset = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    setState(() => _dragOffset += details.delta.dy);
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (_dragOffset.abs() > _dismissDistance || velocity.abs() > 1000) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _dragOffset = 0);
  }

  @override
  Widget build(BuildContext context) {
    final dragProgress = (_dragOffset.abs() / (_dismissDistance * 3)).clamp(
      0.0,
      1.0,
    );
    final multiple = widget.images.length > 1;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black.withValues(alpha: 1 - dragProgress),
        body: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onVerticalDragUpdate: _zoomed ? null : _onVerticalDragUpdate,
                onVerticalDragEnd: _zoomed ? null : _onVerticalDragEnd,
                child: AnimatedContainer(
                  duration: _dragOffset == 0
                      ? const Duration(milliseconds: 200)
                      : Duration.zero,
                  curve: Curves.easeOut,
                  transform: Matrix4.translationValues(0, _dragOffset, 0),
                  child: PageView.builder(
                    controller: _pageController,
                    physics: _zoomed
                        ? const NeverScrollableScrollPhysics()
                        : const PageScrollPhysics(),
                    itemCount: widget.images.length,
                    onPageChanged: (index) => setState(() => _index = index),
                    itemBuilder: (context, index) => _ZoomableImage(
                      image: widget.images[index],
                      onZoomChanged: (zoomed) {
                        if (zoomed != _zoomed) {
                          setState(() => _zoomed = zoomed);
                        }
                      },
                      onTap: () => setState(() => _showsChrome = !_showsChrome),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                ignoring: !_showsChrome,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 150),
                  opacity: _showsChrome && _dragOffset == 0 ? 1 : 0,
                  child: SafeArea(
                    bottom: false,
                    child: SizedBox(
                      height: 56,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (multiple)
                            Text(
                              '${_index + 1} / ${widget.images.length}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          Positioned(
                            left: 4,
                            child: IconButton(
                              onPressed: () => Navigator.of(context).pop(),
                              tooltip: MaterialLocalizations.of(context)
                                  .closeButtonTooltip,
                              icon: const Icon(
                                Icons.close_rounded,
                                color: Colors.white,
                                size: 28,
                              ),
                            ),
                          ),
                        ],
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

class _ZoomableImage extends StatefulWidget {
  const _ZoomableImage({
    required this.image,
    required this.onZoomChanged,
    required this.onTap,
  });

  final ImageProvider image;
  final ValueChanged<bool> onZoomChanged;
  final VoidCallback onTap;

  @override
  State<_ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<_ZoomableImage>
    with SingleTickerProviderStateMixin {
  static const _maxScale = 5.0;
  static const _doubleTapScale = 2.5;

  final _controller = TransformationController();
  late final AnimationController _animationController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
  )..addListener(_onAnimate);
  Animation<Matrix4>? _animation;
  Offset _doubleTapPosition = Offset.zero;
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTransformChanged);
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onTransformChanged)
      ..dispose();
    _animationController.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final zoomed = _controller.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed == _zoomed) return;
    _zoomed = zoomed;
    widget.onZoomChanged(zoomed);
  }

  void _onAnimate() {
    final animation = _animation;
    if (animation != null) _controller.value = animation.value;
  }

  void _onDoubleTap() {
    final Matrix4 end;
    if (_zoomed) {
      end = Matrix4.identity();
    } else {
      // Keep the tapped point under the finger while zooming in.
      final position = _doubleTapPosition;
      end = Matrix4.identity()
        ..translateByDouble(
          -position.dx * (_doubleTapScale - 1),
          -position.dy * (_doubleTapScale - 1),
          0,
          1,
        )
        ..scaleByDouble(_doubleTapScale, _doubleTapScale, 1, 1);
    }
    _animation = Matrix4Tween(begin: _controller.value, end: end).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
    );
    _animationController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      onDoubleTapDown: (details) => _doubleTapPosition = details.localPosition,
      onDoubleTap: _onDoubleTap,
      child: InteractiveViewer(
        transformationController: _controller,
        maxScale: _maxScale,
        onInteractionStart: (_) => _animationController.stop(),
        child: SizedBox.expand(
          child: Hero(
            tag: NoticeImageHeroTag(widget.image),
            child: Image(
              image: widget.image,
              fit: BoxFit.contain,
              // 원본을 디코딩하는 동안에는 상세 화면이 이미 디코딩해 둔 작은
              // 이미지를 보여 준다. 그래야 Hero 전환 중에 이미지가 비지 않는다.
              frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                if (frame != null) return child;
                return Image(
                  image: noticeImagePreview(context, widget.image),
                  fit: BoxFit.contain,
                );
              },
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                final total = progress.expectedTotalBytes;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    child,
                    Center(
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        value: total == null
                            ? null
                            : progress.cumulativeBytesLoaded / total,
                      ),
                    ),
                  ],
                );
              },
              errorBuilder: (context, error, stackTrace) => const Center(
                child: Icon(
                  Icons.broken_image_outlined,
                  color: Colors.white54,
                  size: 48,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
