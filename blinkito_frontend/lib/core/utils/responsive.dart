import 'package:flutter/material.dart';

/// Layout breakpoints and helpers.
///   mobile  < 600  : bottom navigation, compact cards, 2-column grid
///   tablet  < 1024 : 3-4 column grid
///   desktop >= 1024: top navigation bar, centered max-width container, 5-6 columns
class Responsive {
  Responsive._();

  static const double mobileMax = 600;
  static const double tabletMax = 1024;
  static const double maxContentWidth = 1240;

  static double width(BuildContext context) => MediaQuery.sizeOf(context).width;

  static bool isMobile(BuildContext context) => width(context) < mobileMax;
  static bool isTablet(BuildContext context) {
    final w = width(context);
    return w >= mobileMax && w < tabletMax;
  }

  static bool isDesktop(BuildContext context) => width(context) >= tabletMax;

  /// Wide layouts (tablet & desktop) use the top nav bar instead of bottom nav.
  static bool isWide(BuildContext context) => width(context) >= mobileMax;

  static T value<T>(BuildContext context, {required T mobile, T? tablet, T? desktop}) {
    if (isDesktop(context)) return desktop ?? tablet ?? mobile;
    if (isTablet(context)) return tablet ?? mobile;
    return mobile;
  }

  /// Product grid columns for the available width (pass constraints.maxWidth when inside a
  /// constrained container, otherwise screen width is used).
  static int gridColumns(BuildContext context, {double? availableWidth}) {
    final w = availableWidth ?? width(context);
    if (w >= 1200) return 6;
    if (w >= 1000) return 5;
    if (w >= 760) return 4;
    if (w >= 520) return 3;
    return 2;
  }

  static EdgeInsets pagePadding(BuildContext context) => EdgeInsets.symmetric(
        horizontal: value(context, mobile: 12, tablet: 20, desktop: 24),
      );
}

/// Centers content and limits its width on large screens (Flutter Web / desktop).
class ResponsiveWrapper extends StatelessWidget {
  const ResponsiveWrapper({
    super.key,
    required this.child,
    this.maxWidth = Responsive.maxContentWidth,
    this.padding,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      heightFactor: 1, // take the child's height (safe in scroll views and bottom bars)
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: padding == null ? child : Padding(padding: padding!, child: child),
      ),
    );
  }
}

/// Builds a different widget tree per breakpoint.
class ResponsiveBuilder extends StatelessWidget {
  const ResponsiveBuilder({super.key, required this.mobile, this.tablet, this.desktop});

  final WidgetBuilder mobile;
  final WidgetBuilder? tablet;
  final WidgetBuilder? desktop;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        if (w >= Responsive.tabletMax && desktop != null) return desktop!(context);
        if (w >= Responsive.mobileMax && tablet != null) return tablet!(context);
        return mobile(context);
      },
    );
  }
}
