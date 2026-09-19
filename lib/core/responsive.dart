import 'package:flutter/material.dart';

class Responsive {
  static const double mobileMax = 600;
  static const double tabletMax = 1100;
  static const double desktopMin = 1100;
  static const double wideDesktopMin = 1440;

  static bool isMobile(BuildContext context) => MediaQuery.of(context).size.width < mobileMax;
  static bool isTablet(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    return w >= mobileMax && w < desktopMin;
  }
  static bool isDesktop(BuildContext context) => MediaQuery.of(context).size.width >= desktopMin;
  static bool isWideDesktop(BuildContext context) => MediaQuery.of(context).size.width >= wideDesktopMin;

  static double maxContentWidth(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    if (w >= 1600) return 1400;
    if (w >= 1440) return 1280;
    if (w >= 1100) return 1120;
    if (w >= 800) return 720;
    return double.infinity;
  }

  static int gridColumns(BuildContext context, {int mobile = 2, int tablet = 3, int desktop = 4, int wide = 5}) {
    if (isWideDesktop(context)) return wide;
    if (isDesktop(context)) return desktop;
    if (isTablet(context)) return tablet;
    return mobile;
  }
}

class CenteredConstrainedBox extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;
  const CenteredConstrainedBox({super.key, required this.child, this.maxWidth = 720, this.padding});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context).size.width;
    if (mq < Responsive.desktopMin) {
      return child;
    }
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: padding ?? EdgeInsets.zero,
          child: child,
        ),
      ),
    );
  }
}

class ResponsivePadding extends StatelessWidget {
  final Widget child;
  const ResponsivePadding({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    if (Responsive.isDesktop(context)) {
      return Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: child);
    }
    return child;
  }
}

/// Desktop page wrapper: centers content with maxWidth, adds horizontal padding and subtle background
class DesktopCentered extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry padding;
  const DesktopCentered({super.key, required this.child, this.maxWidth = 1280, this.padding = const EdgeInsets.symmetric(horizontal: 24, vertical: 24)});

  @override
  Widget build(BuildContext context) {
    if (!Responsive.isDesktop(context)) return child;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Reusable desktop card wrapper with rounded corners, border and soft shadow
class DesktopCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  const DesktopCard({super.key, required this.child, this.padding, this.margin, this.radius = 16});
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: const Color(0xFFF1F3F5)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 16, offset: const Offset(0, 4))],
      ),
      clipBehavior: Clip.antiAlias,
      padding: padding,
      child: child,
    );
  }
}

/// Desktop-only: shows child centered with limited maxWidth inside a scroll view
class DesktopConstrainedScroll extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const DesktopConstrainedScroll({super.key, required this.child, this.maxWidth = 720});
  @override
  Widget build(BuildContext context) {
    if (!Responsive.isDesktop(context)) return child;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Shows bottom sheet on mobile, dialog on desktop
Future<T?> showResponsiveModal<T>({
  required BuildContext context,
  required Widget Function(BuildContext) builder,
  double maxWidth = 480,
}) {
  if (Responsive.isDesktop(context)) {
    return showDialog<T>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: MediaQuery.of(ctx).size.height * 0.85),
          child: builder(ctx),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.white,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: builder,
  );
}

/// Desktop header bar used on desktop screens: centered, maxWidth limited
class DesktopHeaderBar extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const DesktopHeaderBar({super.key, required this.child, this.maxWidth = 1280});
  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      ),
    );
  }
}
