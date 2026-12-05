import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import 'gradient_waves_backdrop.dart';

/// Carries Vista's themed atmosphere into dense service screens.
class ShowcasePageBackdrop extends StatelessWidget {
  const ShowcasePageBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (GradientWavesBackdrop.isActive(context)) return child;
    if (!(Theme.of(context).extension<AppSemanticTokens>()?.showcaseEffects ??
            false) ||
        MediaQuery.highContrastOf(context)) {
      return child;
    }
    final theme = Theme.of(context);
    final base = theme.scaffoldBackgroundColor;
    final dark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0, .46, 1],
          colors: [
            Color.lerp(base, theme.colorScheme.primary, dark ? .075 : .045)!,
            base,
            Color.lerp(base, theme.colorScheme.secondary, dark ? .05 : .03)!,
          ],
        ),
      ),
      child: child,
    );
  }
}
