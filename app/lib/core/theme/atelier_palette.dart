import 'package:flutter/material.dart';
import 'uni_tokens.dart';

/// The account-scoped Atelier beta's material roles.
/// Cobalt identifies actions; other hues are reserved for meaningful status.
/// Reading surfaces stay neutral around the supplied black metallic mark.
abstract final class AtelierPalette {
  static const canvas = UniTokens.ink;
  static const surface = UniTokens.darkSurface;
  static const raised = UniTokens.darkSurface2;
  static const hairline = UniTokens.darkHairline;
  static const text = UniTokens.ivory;
  static const secondaryText = UniTokens.darkMuted;
  static const accent = UniTokens.ivory;
  static const accentContainer = UniTokens.darkSurface2;
  static const onAccentContainer = UniTokens.ivory;
  static const action = UniTokens.ivory;
  static const actionLight = UniTokens.paperTop;
  static const actionShade = UniTokens.paperMid;
  static const onAction = UniTokens.ink;
  static const onActionSecondary = UniTokens.onPaperMuted;
  static const celadon = UniTokens.ivory;
  static const copper = UniTokens.ivory;
  static const parchment = UniTokens.ivory;
  static const celadonContainer = UniTokens.darkSurface2;
  static const heroTop = UniTokens.darkSurface2;
  static const heroMiddle = UniTokens.darkSurface;
  static const heroBottom = UniTokens.ink;
  static const heroText = UniTokens.ivory;
  static const heroSecondary = UniTokens.darkMuted;
  static const heroBorder = UniTokens.darkHairline;
  static const heroAction = action;
  static const onHeroAction = onAction;
  static const heroScrim = UniTokens.transparent;
  static const atmosphereScrim = Color(0xD10E0D0C);

  /// Categories are actions, not statuses: use the same interaction hue.
  static Color serviceAccent(String kind) => accent;
}
