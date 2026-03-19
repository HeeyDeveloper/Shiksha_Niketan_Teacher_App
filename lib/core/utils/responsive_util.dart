import 'dart:math' as math;

import 'package:flutter/material.dart';

class ResponsiveUtil {
  static const double mobileBreakpoint = 600;
  static const double tabletBreakpoint = 1024;
  static const double desktopBreakpoint = 1024;
  static const double largeDesktopBreakpoint = 1440;
  static const double defaultDesktopMaxWidth = 1400;

  static double screenWidth(BuildContext context) => MediaQuery.sizeOf(context).width;

  static double screenHeight(BuildContext context) => MediaQuery.sizeOf(context).height;

  static bool isMobile(BuildContext context) => isMobileWidth(screenWidth(context));

  static bool isTablet(BuildContext context) => isTabletWidth(screenWidth(context));

  static bool isDesktop(BuildContext context) => isDesktopWidth(screenWidth(context));

  static bool isLargeDesktop(BuildContext context) =>
      isLargeDesktopWidth(screenWidth(context));

  static bool isCompact(BuildContext context) => isCompactWidth(screenWidth(context));

  static bool isUltraCompact(BuildContext context) =>
      isUltraCompactWidth(screenWidth(context));

  static bool isMobileWidth(double width) => width < mobileBreakpoint;

  static bool isTabletWidth(double width) =>
      width >= mobileBreakpoint && width < desktopBreakpoint;

  static bool isDesktopWidth(double width) => width >= desktopBreakpoint;

  static bool isLargeDesktopWidth(double width) => width >= largeDesktopBreakpoint;

  static bool isCompactWidth(double width) => width < 420;

  static bool isUltraCompactWidth(double width) => width < 320;

  static double clampDouble(double value, double min, double max) {
    return math.min(math.max(value, min), max);
  }

  static double pageHorizontalPadding(
    BuildContext context, {
    double mobile = 16,
    double tablet = 24,
    double desktop = 24,
    double largeDesktop = 32,
  }) {
    return horizontalPaddingForWidth(
      screenWidth(context),
      mobile: mobile,
      tablet: tablet,
      desktop: desktop,
      largeDesktop: largeDesktop,
    );
  }

  static double horizontalPaddingForWidth(
    double width, {
    double mobile = 16,
    double tablet = 24,
    double desktop = 24,
    double largeDesktop = 32,
  }) {
    if (isLargeDesktopWidth(width)) return largeDesktop;
    if (isDesktopWidth(width)) return desktop;
    if (isTabletWidth(width)) return tablet;
    return mobile;
  }

  static double contentMaxWidth(
    double width, {
    double desktopMaxWidth = defaultDesktopMaxWidth,
  }) {
    if (!isDesktopWidth(width)) return width;
    return math.min(width, desktopMaxWidth);
  }

  static double cardWidth(
    double width, {
    double horizontalPadding = 24,
    double minWidth = 320,
    double maxWidth = 450,
  }) {
    return clampDouble(width - (horizontalPadding * 2), minWidth, maxWidth);
  }

  static double adaptiveValue(
    double width, {
    required double mobile,
    double? tablet,
    double? desktop,
    double? largeDesktop,
  }) {
    if (isLargeDesktopWidth(width)) {
      return largeDesktop ?? desktop ?? tablet ?? mobile;
    }
    if (isDesktopWidth(width)) {
      return desktop ?? tablet ?? mobile;
    }
    if (isTabletWidth(width)) {
      return tablet ?? mobile;
    }
    return mobile;
  }

  static int adaptiveGridCount(
    double width, {
    required double minTileWidth,
    int minCount = 1,
    int maxCount = 6,
  }) {
    if (width <= 0) return minCount;
    final count = (width / minTileWidth).floor();
    return count.clamp(minCount, maxCount);
  }

  static double adaptiveCardAspectRatio(
    double availableWidth, {
    required int crossAxisCount,
    double spacing = 16,
    double minHeight = 100,
    double minRatio = 1.0,
    double maxRatio = 3.0,
  }) {
    final safeCount = crossAxisCount <= 0 ? 1 : crossAxisCount;
    final cardWidth = safeCount == 1
        ? availableWidth
        : (availableWidth - (spacing * (safeCount - 1))) / safeCount;
    return clampDouble(cardWidth / minHeight, minRatio, maxRatio);
  }

  static double dialogMaxWidth(
    BuildContext context, {
    double preferred = 520,
    double horizontalMargin = 32,
    double minWidth = 280,
  }) {
    final width = screenWidth(context) - horizontalMargin;
    return clampDouble(width, minWidth, preferred);
  }
}
