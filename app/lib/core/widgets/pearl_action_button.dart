import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import 'directional_rim.dart';

/// Compact, theme-aware interpretation of the supplied pearl button for touch UI.
class PearlActionButton extends StatefulWidget {
  const PearlActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.destructive = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool destructive;

  @override
  State<PearlActionButton> createState() => _PearlActionButtonState();
}

class _PearlActionButtonState extends State<PearlActionButton> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = widget.onPressed != null;
    final highContrast = MediaQuery.highContrastOf(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final base = enabled
        ? Color.lerp(
            widget.destructive
                ? (Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xffd04438)
                      : const Color(0xffb42318))
                : scheme.primary,
            Colors.black,
            0.28,
          )!
        : scheme.surfaceContainerHighest;
    final foreground = enabled ? Colors.white : scheme.onSurfaceVariant;
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 180);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Listener(
        onPointerDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onPointerUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onPointerCancel: enabled
            ? (_) => setState(() => _pressed = false)
            : null,
        child: AnimatedScale(
          scale: _pressed && !reduceMotion ? 0.975 : 1,
          duration: duration,
          curve: Curves.easeOutCubic,
          child: AnimatedSlide(
            offset: _pressed && !reduceMotion
                ? const Offset(0, 0.035)
                : Offset.zero,
            duration: duration,
            curve: Curves.easeOutCubic,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                boxShadow: enabled && !highContrast
                    ? [
                        BoxShadow(
                          color: base.withValues(alpha: _pressed ? 0.18 : 0.26),
                          blurRadius: _pressed ? 5 : 12,
                          offset: Offset(0, _pressed ? 2 : 5),
                        ),
                      ]
                    : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: Material(
                  color: base,
                  child: InkWell(
                    onTap: widget.onPressed,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: highContrast
                              ? foreground
                              : Colors.white.withValues(
                                  alpha: enabled ? 0.32 : 0.12,
                                ),
                        ),
                        gradient: enabled && !highContrast
                            ? LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color.lerp(
                                    base,
                                    Colors.white,
                                    _hovered ? 0.22 : 0.16,
                                  )!,
                                  base,
                                  Color.lerp(base, Colors.black, 0.12)!,
                                ],
                              )
                            : null,
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (enabled && !highContrast)
                            Positioned(
                              left: 10,
                              right: 10,
                              top: 3,
                              height: 19,
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(24),
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.white.withValues(
                                          alpha: _hovered ? 0.27 : 0.19,
                                        ),
                                        Colors.transparent,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (widget.icon != null) ...[
                                  Icon(
                                    widget.icon,
                                    size: 17,
                                    color: foreground,
                                  ),
                                  const SizedBox(width: 7),
                                ],
                                Flexible(
                                  child: Text(
                                    widget.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: foreground,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if ((Theme.of(context)
                                      .extension<AppSemanticTokens>()
                                      ?.showcaseEffects ??
                                  false) &&
                              enabled &&
                              !highContrast)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: CustomPaint(
                                  painter: DirectionalRimPainter(
                                    accent: Color.lerp(
                                      widget.destructive
                                          ? scheme.error
                                          : scheme.primary,
                                      widget.destructive
                                          ? scheme.error
                                          : scheme.secondary,
                                      .32,
                                    )!,
                                    radius: 28,
                                    strength: _hovered || _pressed ? .95 : .68,
                                  ),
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
          ),
        ),
      ),
    );
  }
}
