import 'package:flutter/material.dart';
import '../../core/utils/responsive_util.dart';

class SafeResponsiveWrapper extends StatelessWidget {
  final Widget desktop;
  final Widget? tablet;
  final Widget? mobile;

  const SafeResponsiveWrapper({
    super.key,
    required this.desktop,
    this.tablet,
    this.mobile,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= ResponsiveUtil.desktopBreakpoint) {
          return desktop;
        }

        if (constraints.maxWidth >= ResponsiveUtil.mobileBreakpoint) {
          return tablet ?? desktop;
        }

        return mobile ?? tablet ?? desktop;
      },
    );
  }
}
