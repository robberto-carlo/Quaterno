import 'package:flutter/material.dart';

/// Taps and horizontal drags change photos only while the image is not zoomed.
class SwipeablePhoto extends StatefulWidget {
  const SwipeablePhoto({
    super.key,
    required this.child,
    this.onPrevious,
    this.onNext,
  });

  final Widget child;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  State<SwipeablePhoto> createState() => _SwipeablePhotoState();
}

class _SwipeablePhotoState extends State<SwipeablePhoto> {
  final transform = TransformationController();
  Offset movement = Offset.zero;
  bool canSwipe = false;

  bool get unzoomed => transform.value.getMaxScaleOnAxis() <= 1.01;

  @override
  void dispose() {
    transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapUp: (details) {
      if (!unzoomed) return;
      final width = context.size?.width ?? 0;
      if (width <= 0) return;
      if (details.localPosition.dx < width / 2) {
        widget.onPrevious?.call();
      } else {
        widget.onNext?.call();
      }
    },
    child: InteractiveViewer(
      transformationController: transform,
      maxScale: 5,
      onInteractionStart: (details) {
        movement = Offset.zero;
        canSwipe = unzoomed && details.pointerCount == 1;
      },
      onInteractionUpdate: (details) {
        if (details.pointerCount != 1 || !unzoomed) canSwipe = false;
        movement += details.focalPointDelta;
      },
      onInteractionEnd: (_) {
        if (!canSwipe || !unzoomed) return;
        if (movement.dx.abs() < 60 ||
            movement.dx.abs() < movement.dy.abs() * 1.4) {
          return;
        }
        if (movement.dx < 0) {
          widget.onNext?.call();
        } else {
          widget.onPrevious?.call();
        }
      },
      child: widget.child,
    ),
  );
}
