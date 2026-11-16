import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';

/// Theme-aware idle state for the student check-in camera scanner.
class AttendanceScannerPreview extends StatelessWidget {
  const AttendanceScannerPreview({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final clean = AppTheme.isClean(context);
    final roseGold = AppTheme.isRoseGold(context);
    final signature = context.appTokens.signature && !roseGold;
    final light = theme.brightness == Brightness.light;
    final accent = colors.primary;
    final base = clean
        ? colors.surfaceContainerLowest
        : colors.surfaceContainerLow;
    final tinted = Color.lerp(
      colors.surfaceContainerHigh,
      accent,
      clean
          ? 0.10
          : signature
          ? 0.13
          : roseGold
          ? 0.16
          : 0.20,
    )!;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [base, tinted],
        ),
        border: Border.all(
          color: accent.withValues(alpha: light ? 0.28 : 0.42),
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.square(
            dimension: 150,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    accent.withValues(alpha: light ? 0.14 : 0.18),
                    accent.withValues(alpha: 0),
                  ],
                ),
              ),
              child: Icon(
                Icons.qr_code_scanner_rounded,
                color: accent,
                size: 76,
              ),
            ),
          ),
          Positioned(
            top: 18,
            left: 18,
            child: Text(
              'CAMERA SCANNER',
              style: theme.textTheme.labelSmall?.copyWith(
                color: accent,
                letterSpacing: 1.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Positioned(
            bottom: 18,
            left: 18,
            right: 18,
            child: Text(
              'Scan the code displayed by campus staff',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
