import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// A widget that wraps its child with all common gestures and exposes callbacks for each.
/// Users can customize the behavior by providing their own callbacks.
class CustomizableGestureWrapper extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  final VoidCallback? onTapDown;
  final VoidCallback? onTapCancel;
  final VoidCallback? onTapUp;
  final VoidCallback? onVerticalDrag;
  final VoidCallback? onHorizontalDrag;
  final VoidCallback? onPan;
  final VoidCallback? onScaleStart;
  final VoidCallback? onScaleUpdate;
  final VoidCallback? onScaleEnd;
  final VoidCallback? onHover;
  final VoidCallback? onScroll;
  final VoidCallback? onPointerSignal;

  const CustomizableGestureWrapper({
    super.key,
    required this.child,
    this.onTap,
    this.onDoubleTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.onTapDown,
    this.onTapCancel,
    this.onTapUp,
    this.onVerticalDrag,
    this.onHorizontalDrag,
    this.onPan,
    this.onScaleStart,
    this.onScaleUpdate,
    this.onScaleEnd,
    this.onHover,
    this.onScroll,
    this.onPointerSignal,
  });

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: (event) {
        if (onPointerSignal != null) onPointerSignal!();
        if (event is PointerScrollEvent && onScroll != null) onScroll!();
      },
      child: MouseRegion(
        onHover: (_) => onHover?.call(),
        child: GestureDetector(
          onTap: onTap,
          onDoubleTap: onDoubleTap,
          onLongPress: onLongPress,
          onSecondaryTap: onSecondaryTap,
          onTapDown: onTapDown != null ? (_) => onTapDown!() : null,
          onTapCancel: onTapCancel,
          onTapUp: onTapUp != null ? (_) => onTapUp!() : null,
          onVerticalDragStart: onVerticalDrag != null ? (_) => onVerticalDrag!() : null,
          onHorizontalDragStart: onHorizontalDrag != null ? (_) => onHorizontalDrag!() : null,
          onPanStart: onPan != null ? (_) => onPan!() : null,
          onScaleStart: onScaleStart != null ? (_) => onScaleStart!() : null,
          onScaleUpdate: onScaleUpdate != null ? (_) => onScaleUpdate!() : null,
          onScaleEnd: onScaleEnd != null ? (_) => onScaleEnd!() : null,
          behavior: HitTestBehavior.opaque,
          child: child,
        ),
      ),
    );
  }
}
