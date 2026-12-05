import 'package:flutter/material.dart';

import '../../../core/widgets/card_tilt_surface.dart';

/// Compatibility wrapper for Atelier's shared touch/hover card material.
class AtelierSpecularSurface extends StatelessWidget {
  const AtelierSpecularSurface({
    super.key,
    required this.child,
    this.radius = 26,
  });
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) =>
      CardTiltSurface(radius: radius, child: child);
}
