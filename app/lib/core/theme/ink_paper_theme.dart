import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_tokens.dart';
import 'uni_tokens.dart';

abstract final class InkPaperTheme {
  static ThemeData get data => uniserve;
  // Preserve the approved original Ink & Paper material as a named brand theme.
  static ThemeData get uniserve =>
      fromTokens(UniTokens.uniserve, Brightness.dark);
  static ThemeData get dark => fromTokens(UniTokens.dark, Brightness.dark);
  static ThemeData get light => fromTokens(UniTokens.light, Brightness.light);
  static ThemeData fromTokens(UniTokens t, Brightness brightness) {
    GoogleFonts.config.allowRuntimeFetching = false;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: t.text,
          brightness: brightness,
        ).copyWith(
          primary: t.primaryGradient.colors[1],
          onPrimary: t.onPrimary,
          primaryContainer: t.primaryGradient.colors[1],
          onPrimaryContainer: t.onPrimary,
          secondary: t.primaryGradient.colors[1],
          onSecondary: t.onPrimary,
          secondaryContainer: t.surface2,
          onSecondaryContainer: t.text,
          tertiary: t.primaryGradient.colors[1],
          onTertiary: t.onPrimary,
          surface: t.background,
          onSurface: t.text,
          onSurfaceVariant: t.muted,
          surfaceContainerLowest: t.background,
          surfaceContainerLow: t.surface,
          surfaceContainer: t.surface,
          surfaceContainerHigh: t.surface2,
          surfaceContainerHighest: t.surface2,
          outline: t.hairline,
          outlineVariant: t.hairline,
          error: t.accentText,
          onError: t.background,
        );
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
    );
    final inter = base.textTheme
        .apply(
          fontFamily: 'Inter',
          bodyColor: t.text,
          displayColor: t.text,
          fontFamilyFallback: UniTokens.bodyFallback,
        )
        .copyWith(
          bodyMedium: GoogleFonts.inter(
            fontSize: 15,
            height: 1.4,
            color: t.text,
            fontWeight: FontWeight.w400,
            textStyle: TextStyle(fontFamilyFallback: UniTokens.bodyFallback),
          ),
        );
    final text = inter.copyWith(
      displayLarge: GoogleFonts.newsreader(textStyle: t.heading(54)),
      displayMedium: t.heading(46),
      displaySmall: t.heading(40),
      headlineLarge: t.heading(40),
      headlineMedium: t.heading(34),
      headlineSmall: t.heading(28),
      bodyLarge: inter.bodyLarge?.copyWith(fontSize: 16, height: 1.4),
      bodyMedium: inter.bodyMedium?.copyWith(fontSize: 15, height: 1.4),
      bodySmall: inter.bodySmall?.copyWith(fontSize: 13, height: 1.35),
      labelSmall: inter.labelSmall?.copyWith(fontSize: 12.5),
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(UniTokens.cardRadius),
      side: BorderSide(color: t.hairline),
    );
    return base.copyWith(
      textTheme: text,
      scaffoldBackgroundColor: t.background,
      canvasColor: t.background,
      extensions: [
        t,
        (brightness == Brightness.dark
                ? AppSemanticTokens.dark(scheme)
                : AppSemanticTokens.light(scheme))
            .copyWith(
              glassFill: t.surface,
              glassBorder: t.hairline,
              positive: t.text,
              spotlight: t.text.withValues(alpha: .1),
              brandGlow: t.text.withValues(alpha: .08),
            ),
      ],
      splashColor: t.text.withValues(alpha: .08),
      highlightColor: t.text.withValues(alpha: .04),
      dividerColor: t.hairline,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: brightness == Brightness.light
            ? SystemUiOverlayStyle.dark.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: t.background,
              )
            : SystemUiOverlayStyle.light.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: t.background,
              ),
        foregroundColor: t.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: t.heading(34),
        toolbarHeight: 78,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: t.surface,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        labelStyle: TextStyle(color: t.muted, fontSize: 14),
        hintStyle: TextStyle(color: t.muted, fontSize: 15),
        helperStyle: TextStyle(color: t.muted, fontSize: 13),
        helperMaxLines: 3,
        prefixIconColor: t.muted,
        suffixIconColor: t.muted,
        contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: t.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: t.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: t.text),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style:
            FilledButton.styleFrom(
              backgroundColor: t.text,
              foregroundColor: t.onPrimary,
              minimumSize: Size(44, 54),
              textStyle: inter.labelLarge?.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(UniTokens.controlRadius),
              ),
            ).copyWith(
              backgroundBuilder: (context, states, child) => DecoratedBox(
                decoration: BoxDecoration(
                  gradient: states.contains(WidgetState.disabled)
                      ? null
                      : context.uniTokens.primaryGradient,
                  borderRadius: BorderRadius.circular(UniTokens.controlRadius),
                ),
                child: child,
              ),
            ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: t.text,
          minimumSize: Size(44, 52),
          textStyle: inter.labelLarge?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
          side: BorderSide(color: t.hairline),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(UniTokens.controlRadius),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: t.text,
          minimumSize: Size(44, 44),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: Size(44, 44)),
      ),
      badgeTheme: BadgeThemeData(backgroundColor: t.accent, textColor: t.text),
      cardTheme: CardThemeData(
        color: t.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: shape,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.surface,
        surfaceTintColor: Colors.transparent,
        shape: shape,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: t.surface,
        modalBackgroundColor: t.surface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: t.muted,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: t.surface2,
        contentTextStyle: TextStyle(color: t.text),
        actionTextColor: t.text,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: t.text,
        selectionColor: t.text.withValues(alpha: .2),
        selectionHandleColor: t.text,
      ),
    );
  }
}
