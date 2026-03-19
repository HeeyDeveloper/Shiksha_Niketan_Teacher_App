import 'package:flutter/material.dart';

import '../../core/utils/responsive_util.dart';

class ResponsiveViewportFrame extends StatelessWidget {
  final Widget child;
  final double? maxWidth;
  final Alignment alignment;
  final EdgeInsetsGeometry padding;
  final bool fillHeight;

  const ResponsiveViewportFrame({
    super.key,
    required this.child,
    this.maxWidth,
    this.alignment = Alignment.topCenter,
    this.padding = EdgeInsets.zero,
    this.fillHeight = false,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth > ResponsiveUtil.desktopBreakpoint;
        final shouldExpandToFullWidth = maxWidth == null && isDesktop;
        final resolvedMaxWidth = maxWidth ??
            ResponsiveUtil.contentMaxWidth(constraints.maxWidth);

        Widget content = Padding(
          padding: padding,
          child: child,
        );

        if (fillHeight && constraints.maxHeight.isFinite) {
          content = SizedBox(
            width: double.infinity,
            height: constraints.maxHeight,
            child: content,
          );
        } else {
          content = SizedBox(width: double.infinity, child: content);
        }

        if (shouldExpandToFullWidth) {
          return SizedBox(width: double.infinity, child: content);
        }

        return Align(
          alignment: alignment,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: resolvedMaxWidth,
            ),
            child: content,
          ),
        );
      },
    );
  }
}
