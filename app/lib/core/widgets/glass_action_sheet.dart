import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import 'directional_rim.dart';
import 'spring_pressable.dart';

class GlassAction {
  const GlassAction({
    required this.label,
    required this.icon,
    required this.onSelected,
    this.destructive = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onSelected;
  final bool destructive;
}

Future<void> showGlassActionSheet({
  required BuildContext context,
  required String title,
  String? message,
  required List<GlassAction> actions,
}) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  barrierColor: Colors.black.withValues(alpha: 0.34),
  builder: (sheetContext) {
    final colors = Theme.of(sheetContext).colorScheme;
    final dark = Theme.of(sheetContext).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surface.withValues(alpha: dark ? 0.84 : 0.88),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(
                color: Colors.white.withValues(alpha: dark ? 0.12 : 0.55),
              ),
            ),
            child: CustomPaint(
              foregroundPainter:
                  (Theme.of(sheetContext)
                              .extension<AppSemanticTokens>()
                              ?.showcaseEffects ??
                          false) &&
                      !MediaQuery.highContrastOf(sheetContext)
                  ? DirectionalRimPainter(
                      accent: Color.lerp(
                        colors.primary,
                        colors.secondary,
                        .32,
                      )!,
                      radius: 30,
                      strength: .8,
                    )
                  : null,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 38,
                      height: 5,
                      decoration: BoxDecoration(
                        color: colors.onSurfaceVariant.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      title,
                      style: Theme.of(sheetContext).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    if (message != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    ],
                    const SizedBox(height: 14),
                    for (final action in actions)
                      SpringPressable(
                        child: ListTile(
                          minTileHeight: 52,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          leading: Icon(
                            action.icon,
                            color: action.destructive
                                ? colors.error
                                : colors.primary,
                          ),
                          title: Text(
                            action.label,
                            style: TextStyle(
                              color: action.destructive ? colors.error : null,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            action.onSelected();
                          },
                        ),
                      ),
                    const SizedBox(height: 4),
                    SpringPressable(
                      child: SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          child: const Text('Cancel'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  },
);
