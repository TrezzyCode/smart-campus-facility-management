import 'package:flutter/material.dart';

import 'ink_paper_theme.dart';
import 'uni_tokens.dart';

enum AppAppearance { system, uniserve, light, dark }

extension AppAppearanceTheme on AppAppearance {
  ThemeMode get themeMode => switch (this) {
    AppAppearance.system => ThemeMode.system,
    AppAppearance.light => ThemeMode.light,
    AppAppearance.uniserve || AppAppearance.dark => ThemeMode.dark,
  };
  String get label => switch (this) {
    AppAppearance.system => 'System',
    AppAppearance.uniserve => 'UniServe',
    AppAppearance.light => 'Light',
    AppAppearance.dark => 'Dark',
  };
}

abstract final class AppTheme {
  static const appearanceKey = 'uniserve.appearance';
  static const appearanceVersionKey = 'uniserve.ink_paper_appearance_v2';
  static String accountKey(String base, String userId) => '$base.$userId';
  static ThemeData get light => InkPaperTheme.light;
  static ThemeData get dark => InkPaperTheme.dark;
  static ThemeData get uniserve => InkPaperTheme.uniserve;

  // Layout compatibility hooks: no exposed beta controls or legacy layouts.
  static const atelierLayoutKey = 'uniserve.atelier_layout_enabled';
  static final atelierLayoutEnabled = ValueNotifier<bool>(true);
  static const showcaseLayoutKey = 'uniserve.showcase_layout_enabled';
  static const journalLayoutKey = 'uniserve.journal_layout_enabled';
  static final showcaseLayoutEnabled = ValueNotifier<bool>(false);
  static final journalLayoutEnabled = ValueNotifier<bool>(false);
  static const roseGoldUnlockKey = 'uniserve.rose_gold_unlocked';
  static const cleanUnlockKey = 'uniserve.clean_unlocked';
  static final roseGoldUnlocked = ValueNotifier<bool>(false);
  static final cleanUnlocked = ValueNotifier<bool>(false);
  static AppAppearance resolveAppearance(
    String? stored, {
    bool roseGoldUnlocked = false,
    bool cleanUnlocked = false,
  }) => switch (stored) {
    'light' || 'clean' => AppAppearance.light,
    'uniserve' => AppAppearance.uniserve,
    'dark' || 'roseGold' => AppAppearance.dark,
    _ => AppAppearance.system,
  };
  static bool isRoseGold(BuildContext context) => false;
  static bool isClean(BuildContext context) => false;
  static Color cleanIconColor(String kind) =>
      InkPaperTheme.light.colorScheme.onSurface;
  static ThemeData withAtelier(ThemeData base, {required bool enabled}) =>
      !enabled || base.extension<UniTokens>() != null
      ? base
      : (base.brightness == Brightness.light ? light : dark);
  static ThemeData withJournal(ThemeData base, {required bool enabled}) =>
      withAtelier(base, enabled: enabled);
  static ThemeData withShowcaseEffects(
    ThemeData base, {
    required bool enabled,
  }) => withAtelier(base, enabled: enabled);
}

class AppBrandLogo extends StatelessWidget {
  const AppBrandLogo({
    super.key,
    this.fit = BoxFit.cover,
    this.transparent = false,
  });
  final BoxFit fit;
  final bool transparent;

  @override
  Widget build(BuildContext context) {
    final mark = Image.asset(
      'assets/brand/uniserve_mark.png',
      fit: fit,
      filterQuality: FilterQuality.medium,
    );
    if (transparent) return mark;
    // The black metallic mark stays on a light plate across all themes.
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: ColoredBox(
        color: const Color(0xFFF8F6F2),
        child: Padding(padding: const EdgeInsets.all(2), child: mark),
      ),
    );
  }
}
