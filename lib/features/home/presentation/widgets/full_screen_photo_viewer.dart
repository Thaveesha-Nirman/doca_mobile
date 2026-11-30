import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class FullScreenPhotoViewer extends StatefulWidget {
  const FullScreenPhotoViewer({
    required this.photos,
    this.initialIndex = 0,
    super.key,
  });

  final List<Uint8List> photos;
  final int initialIndex;

  static Future<void> open(
    BuildContext context, {
    required List<Uint8List> photos,
    int initialIndex = 0,
  }) {
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black,
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        pageBuilder: (_, _, _) => FullScreenPhotoViewer(
          photos: photos,
          initialIndex: initialIndex,
        ),
        transitionsBuilder: (_, animation, _, child) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOut,
            ),
            child: child,
          );
        },
      ),
    );
  }

  @override
  State<FullScreenPhotoViewer> createState() => _FullScreenPhotoViewerState();
}

class _FullScreenPhotoViewerState extends State<FullScreenPhotoViewer> {
  late final PageController _pageController;
  late int _currentIndex;
  bool _isZoomed = false;
  double _dragOffsetY = 0.0;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.photos.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    if (_isZoomed) return;
    setState(() {
      _dragOffsetY = (_dragOffsetY + details.delta.dy).clamp(-220.0, 260.0);
    });
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    if (_isZoomed) return;
    final velocity = details.primaryVelocity ?? 0.0;
    if (_dragOffsetY.abs() > 100 || velocity.abs() > 700) {
      HapticFeedback.selectionClick();
      Navigator.of(context).pop();
    } else {
      setState(() => _dragOffsetY = 0.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.photos.length;
    final dragRatio = (_dragOffsetY.abs() / 240.0).clamp(0.0, 1.0);
    final bgAlpha = (1.0 - dragRatio * 0.55).clamp(0.45, 1.0);

    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: bgAlpha),
      body: GestureDetector(
        onVerticalDragUpdate: _onVerticalDragUpdate,
        onVerticalDragEnd: _onVerticalDragEnd,
        child: Stack(
          children: [
            // Swipeable, smoothly animated pinch-to-zoom pager
            AnimatedContainer(
              duration: _dragOffsetY == 0
                  ? const Duration(milliseconds: 180)
                  : Duration.zero,
              curve: Curves.easeOutCubic,
              transform: Matrix4.translationValues(0, _dragOffsetY, 0),
              child: PageView.builder(
                controller: _pageController,
                physics: _isZoomed
                    ? const NeverScrollableScrollPhysics()
                    : const BouncingScrollPhysics(),
                itemCount: total,
                onPageChanged: (index) {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _currentIndex = index;
                    _isZoomed = false;
                  });
                },
                itemBuilder: (_, index) {
                  return _ZoomablePhotoPage(
                    bytes: widget.photos[index],
                    onZoomChanged: (zoomed) {
                      if (_isZoomed != zoomed) {
                        setState(() => _isZoomed = zoomed);
                      }
                    },
                  );
                },
              ),
            ),

            // Top bar: crisp close pill + subtle counter
            SafeArea(
              child: AnimatedOpacity(
                opacity: dragRatio > 0.15 ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 150),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          Navigator.of(context).pop();
                        },
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.52),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                              width: 0.8,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (total > 1)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.52),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            '${_currentIndex + 1} / $total',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

            // Bottom pagination dots + subtle hint
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.viewPaddingOf(context).bottom + 20,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: dragRatio > 0.15 ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 150),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (total > 1) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(total, (i) {
                            final active = i == _currentIndex;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOutCubic,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              height: 5,
                              width: active ? 18 : 5,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(
                                  alpha: active ? 0.95 : 0.35,
                                ),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 10),
                      ],
                      Text(
                        _isZoomed
                            ? 'Double-tap to reset'
                            : 'Pinch to zoom · Swipe down to close',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.68),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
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

class _ZoomablePhotoPage extends StatefulWidget {
  const _ZoomablePhotoPage({
    required this.bytes,
    required this.onZoomChanged,
  });

  final Uint8List bytes;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_ZoomablePhotoPage> createState() => _ZoomablePhotoPageState();
}

class _ZoomablePhotoPageState extends State<_ZoomablePhotoPage>
    with SingleTickerProviderStateMixin {
  final TransformationController _controller = TransformationController();
  late final AnimationController _zoomAnimController;
  Animation<Matrix4>? _zoomAnimation;
  TapDownDetails? _doubleTapDetails;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_notifyZoomState);
    _zoomAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(() {
        if (_zoomAnimation != null) {
          _controller.value = _zoomAnimation!.value;
        }
      });
  }

  @override
  void dispose() {
    _zoomAnimController.dispose();
    _controller.removeListener(_notifyZoomState);
    _controller.dispose();
    super.dispose();
  }

  void _notifyZoomState() {
    final scale = _controller.value.getMaxScaleOnAxis();
    widget.onZoomChanged(scale > 1.05);
  }

  void _handleDoubleTap() {
    HapticFeedback.selectionClick();
    final currentScale = _controller.value.getMaxScaleOnAxis();
    final Matrix4 targetMatrix;

    if (currentScale > 1.05) {
      targetMatrix = Matrix4.identity();
    } else {
      const double targetScale = 2.5;
      final tapPos = _doubleTapDetails?.localPosition;
      if (tapPos != null) {
        final dx = -tapPos.dx * (targetScale - 1);
        final dy = -tapPos.dy * (targetScale - 1);
        targetMatrix = Matrix4.diagonal3Values(targetScale, targetScale, 1.0)
          ..setTranslationRaw(dx, dy, 0.0);
      } else {
        targetMatrix = Matrix4.diagonal3Values(targetScale, targetScale, 1.0);
      }
    }

    _zoomAnimation = Matrix4Tween(
      begin: _controller.value,
      end: targetMatrix,
    ).animate(
      CurvedAnimation(
        parent: _zoomAnimController,
        curve: Curves.easeOutCubic,
      ),
    );
    _zoomAnimController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: (details) => _doubleTapDetails = details,
      onDoubleTap: _handleDoubleTap,
      child: InteractiveViewer(
        transformationController: _controller,
        minScale: 1.0,
        maxScale: 4.0,
        child: SizedBox.expand(
          child: Center(
            child: Image.memory(
              widget.bytes,
              fit: BoxFit.contain,
              gaplessPlayback: true,
            ),
          ),
        ),
      ),
    );
  }
}
