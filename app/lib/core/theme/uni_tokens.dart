import 'package:flutter/material.dart';

/// Ink & Paper: one source for colour, texture, scale and effect budgets.
@immutable
class UniTokens extends ThemeExtension<UniTokens> {
  static const ink = Color(0xFF0E0D0C);
  static const darkSurface = Color(0xFF171513);
  static const darkSurface2 = Color(0xFF211D19);
  static const darkHairline = Color(0xFF2D2924);
  static const ivory = Color(0xFFF2EEE6);
  // Raised slightly from the reference #9A9288 to protect small text on surfaces.
  static const darkMuted = Color(0xFFAAA196);
  static const seal = Color(0xFFD2492F);
  static const sealText = Color(0xFFE8725A);
  static const onPaperMuted = Color(0xFF5A5349);
  static const paperTop = Color(0xFFFCF9F2);
  static const paperMid = Color(0xFFE6DFD1);
  static const paperBottom = Color(0xFFF4F0E7);
  static const amber = Color(0xFFD6AA6E);
  static const transparent = Color(0x000E0D0C);
  static const pageEdge = 20.0;
  static const sectionGap = 28.0;
  static const cardRadius = 26.0;
  static const heroRadius = 30.0;
  static const controlRadius = 20.0;
  static const navRadius = 36.0;
  static const bodySize = 15.0;
  static const metaSize = 13.0;
  static const titleSize = 40.0;
  static const cardTitleSize = 28.0;
  static const greetingSize = 54.0;
  static const entrance = Duration(milliseconds: 450);
  static const entranceStep = Duration(milliseconds: 60);
  static const navMotion = Duration(milliseconds: 320);
  static const paper = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [paperTop, paperMid, paperBottom],
    stops: [0, .58, 1],
  );
  static const edge = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x52F2EEE6), Color(0x0DF2EEE6), Color(0x21F2EEE6)],
    stops: [0, .52, 1],
  );
  static const pageReadScrim = Color(0x9C0E0D0C);
  static const darkGrainOpacity = .085;
  static const ensoDark = Color(0x120E0D0C);
  static const ensoLight = Color(0x1FF2EEE6);
  static const navShadow = BoxShadow(
    color: Color(0x8C000000),
    offset: Offset(0, 14),
    blurRadius: 34,
  );
  static const paperShadow = BoxShadow(
    color: Color(0x1AF2EEE6),
    offset: Offset(0, 5),
    blurRadius: 28,
  );
  static const navGlow = BoxShadow(
    color: Color(0x33F2EEE6),
    offset: Offset(0, 3),
    blurRadius: 24,
  );
  static const bodyFallback = ['NotoSansSC'];
  static const headingFallback = ['NotoSerifSC'];

  static bool isActive(BuildContext context) =>
      Theme.of(context).extension<UniTokens>() != null;
  static TextStyle editorial(
    double size, {
    Color color = ivory,
    bool italic = false,
  }) => TextStyle(
    fontFamily: 'Newsreader',
    fontFamilyFallback: headingFallback,
    fontSize: size,
    fontWeight: FontWeight.w400,
    fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    color: color,
    height: 1.05,
    letterSpacing: -size * .025,
  );
  static const label = TextStyle(
    fontFamily: 'Inter',
    fontFamilyFallback: bodyFallback,
    fontSize: 11.5,
    color: darkMuted,
    letterSpacing: 1.84,
    height: 1.4,
  );

  const UniTokens({
    this.background = ink,
    this.surface = darkSurface,
    this.surface2 = darkSurface2,
    this.hairline = darkHairline,
    this.text = ivory,
    this.muted = darkMuted,
    this.accent = seal,
    this.accentText = sealText,
    this.onPrimary = ink,
    this.onPrimaryMuted = onPaperMuted,
    this.selectedFill = ivory,
    this.onSelected = ink,
    this.heroText = ivory,
    this.heroMuted = darkMuted,
    this.heroGlow = const Color.fromRGBO(210, 73, 47, .12),
    this.pageScrim = pageReadScrim,
    this.glowColor = const Color(0x1AF2EEE6),
    this.ensoPrimary = ensoDark,
    this.ensoSurface = ensoLight,
    this.primaryGradient = paper,
    this.cardBorderGradient = edge,
    this.cardGradient = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [darkSurface2, darkSurface],
    ),
    this.placeholderGradient = const LinearGradient(
      colors: [darkSurface2, darkSurface],
    ),
    this.heroDecoration = const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [darkSurface2, Color(0xFF141210)],
      ),
    ),
    this.cardShadows = const [],
    this.navigationShadows = const [navShadow],
    this.auroraLayers = const [
      RadialGradient(
        center: Alignment(1, -1),
        radius: .9,
        colors: [Color(0x4DD2492F), Color(0x00D2492F)],
        stops: [0, .68],
      ),
      RadialGradient(
        center: Alignment(-1, -1),
        radius: 1,
        colors: [Color(0x33D6AA6E), Color(0x00D6AA6E)],
        stops: [0, .65],
      ),
      RadialGradient(
        center: Alignment(0, 1.2),
        radius: .9,
        colors: [Color(0x12F2EEE6), Color(0x00F2EEE6)],
      ),
    ],
    this.grainOpacity = .10,
    this.grainBlendMode = BlendMode.srcOver,
    this.effects = true,
  });
  final Color background;
  final Color surface;
  final Color surface2;
  final Color hairline;
  final Color text;
  final Color muted;
  final Color accent;
  final Color accentText;
  final Color onPrimary;
  final Color onPrimaryMuted;
  final Color selectedFill;
  final Color onSelected;
  final Color heroText;
  final Color heroMuted;
  final Color heroGlow;
  final Color pageScrim;
  final Color glowColor;
  final Color ensoPrimary;
  final Color ensoSurface;
  final LinearGradient primaryGradient;
  final LinearGradient cardBorderGradient;
  final LinearGradient cardGradient;
  final LinearGradient placeholderGradient;
  final BoxDecoration heroDecoration;
  final List<BoxShadow> cardShadows;
  final List<BoxShadow> navigationShadows;
  final List<Gradient> auroraLayers;
  final double grainOpacity;
  final BlendMode grainBlendMode;
  final bool effects;
  // The original warm brand palette is independent of the neutral Dark mode.
  static const uniserve = UniTokens(grainOpacity: darkGrainOpacity);
  static const dark = UniTokens(
    background: Color(0xFF111214),
    surface: Color(0xFF1B1D20),
    surface2: Color(0xFF25282D),
    hairline: Color(0xFF35393F),
    text: Color(0xFFF1F3F5),
    muted: Color(0xFFA9AFB7),
    accent: Color(0xFFD95F4A),
    accentText: Color(0xFFF08472),
    onPrimary: Color(0xFF111214),
    onPrimaryMuted: Color(0xFF454B53),
    selectedFill: Color(0xFFF1F3F5),
    onSelected: Color(0xFF111214),
    heroText: Color(0xFFF1F3F5),
    heroMuted: Color(0xFFB6BDC5),
    heroGlow: Color(0x0FF1F3F5),
    pageScrim: Color(0x9C111214),
    glowColor: Color(0x14C8CDD3),
    ensoPrimary: Color(0x17111214),
    ensoSurface: Color(0x1FF1F3F5),
    primaryGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFF5F6F7), Color(0xFFC8CDD3), Color(0xFFE4E8EC)],
      stops: [0, .58, 1],
    ),
    cardBorderGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0x42F1F3F5), Color(0x0DF1F3F5), Color(0x21F1F3F5)],
      stops: [0, .52, 1],
    ),
    cardGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF23262B), Color(0xFF1B1D20)],
    ),
    placeholderGradient: LinearGradient(
      colors: [Color(0xFF2D3137), Color(0xFF202328)],
    ),
    heroDecoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF292D33), Color(0xFF191C20)],
      ),
    ),
    auroraLayers: [
      RadialGradient(
        center: Alignment(1, -1),
        radius: .9,
        colors: [Color(0x14C8CED6), Color(0x00C8CED6)],
        stops: [0, .68],
      ),
      RadialGradient(
        center: Alignment(-1, -1),
        radius: 1,
        colors: [Color(0x0F8B939F), Color(0x008B939F)],
        stops: [0, .65],
      ),
      RadialGradient(
        center: Alignment(0, 1.2),
        radius: .9,
        colors: [Color(0x0DE4E8EC), Color(0x00E4E8EC)],
      ),
    ],
    grainOpacity: .06,
  );
  static const light = UniTokens(
    background: Color(0xFFF4F2EA),
    surface: Color(0xFFFEFDFA),
    surface2: Color(0xFFEFEBE0),
    hairline: Color(0xFFE4E0D4),
    text: Color(0xFF1A1917),
    muted: Color(0xFF6B665C),
    accent: Color(0xFFC96442),
    accentText: Color(0xFFB4452A),
    onPrimary: Color(0xFFF4F2EA),
    onPrimaryMuted: Color(0xFFF4F2EA),
    selectedFill: Color(0xFF1A1917),
    onSelected: Color(0xFFF4F2EA),
    heroText: Color(0xFF1A1917),
    heroMuted: Color(0xFF6B665C),
    // Keep muted copy readable even at the darkest, fully tinted hero corner.
    heroGlow: Color(0x0DC96442),
    pageScrim: Color(0x88F4F2EA),
    glowColor: Color(0x13A64926),
    ensoPrimary: Color(0x1FF4F2EA),
    ensoSurface: Color(0x141A1917),
    // Slightly deepen the brightest clay stop to meet 4.5:1 with cream small text.
    primaryGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFB45130), Color(0xFFB2522F), Color(0xFFA64926)],
      stops: [0, .58, 1],
    ),
    cardBorderGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFFFFFFF), Color(0xFFE6E1D4), Color(0xFFDFD9CA)],
      stops: [0, .52, 1],
    ),
    cardGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFFFFFFF), Color(0xFFFEFDFA)],
    ),
    heroDecoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFCF6EC), Color(0xFFF4EADB)],
      ),
    ),
    placeholderGradient: LinearGradient(
      colors: [Color(0xFFEAE4D6), Color(0xFFDCD4C2)],
    ),
    cardShadows: [
      BoxShadow(color: Color(0x0F563922), offset: Offset(0, 1), blurRadius: 2),
      BoxShadow(
        color: Color(0x0F563922),
        offset: Offset(0, 12),
        blurRadius: 28,
      ),
    ],
    navigationShadows: [
      BoxShadow(
        color: Color(0x19563922),
        offset: Offset(0, 14),
        blurRadius: 34,
      ),
    ],
    auroraLayers: [
      RadialGradient(
        center: Alignment(1, -1),
        radius: .9,
        colors: [Color(0x42C96442), Color(0x00C96442)],
        stops: [0, .68],
      ),
      RadialGradient(
        center: Alignment(-1, -1),
        radius: 1,
        colors: [Color(0x33D6AA6E), Color(0x00D6AA6E)],
        stops: [0, .65],
      ),
      RadialGradient(
        center: Alignment(0, 1.2),
        radius: .9,
        colors: [Color(0x0FD6AA6E), Color(0x00D6AA6E)],
      ),
    ],
    grainOpacity: .07,
    grainBlendMode: BlendMode.multiply,
  );

  TextStyle heading(double size, {Color? color, bool italic = false}) =>
      editorial(size, color: color ?? text, italic: italic);
  TextStyle get caption => label.copyWith(color: muted);
  List<BoxShadow> get primaryShadows => [
    BoxShadow(color: glowColor, offset: const Offset(0, 5), blurRadius: 28),
  ];
  SweepGradient get avatarRim =>
      SweepGradient(colors: [text, text.withValues(alpha: .06), text]);
  @override
  UniTokens copyWith({
    Color? background,
    Color? surface,
    Color? surface2,
    Color? hairline,
    Color? text,
    Color? muted,
    Color? accent,
    Color? accentText,
    Color? onPrimary,
    Color? onPrimaryMuted,
    Color? selectedFill,
    Color? onSelected,
    Color? heroText,
    Color? heroMuted,
    Color? heroGlow,
    Color? pageScrim,
    Color? glowColor,
    Color? ensoPrimary,
    Color? ensoSurface,
    LinearGradient? primaryGradient,
    LinearGradient? cardBorderGradient,
    LinearGradient? cardGradient,
    LinearGradient? placeholderGradient,
    BoxDecoration? heroDecoration,
    List<BoxShadow>? cardShadows,
    List<BoxShadow>? navigationShadows,
    List<Gradient>? auroraLayers,
    double? grainOpacity,
    BlendMode? grainBlendMode,
    bool? effects,
  }) => UniTokens(
    background: background ?? this.background,
    surface: surface ?? this.surface,
    surface2: surface2 ?? this.surface2,
    hairline: hairline ?? this.hairline,
    text: text ?? this.text,
    muted: muted ?? this.muted,
    accent: accent ?? this.accent,
    accentText: accentText ?? this.accentText,
    onPrimary: onPrimary ?? this.onPrimary,
    onPrimaryMuted: onPrimaryMuted ?? this.onPrimaryMuted,
    selectedFill: selectedFill ?? this.selectedFill,
    onSelected: onSelected ?? this.onSelected,
    heroText: heroText ?? this.heroText,
    heroMuted: heroMuted ?? this.heroMuted,
    heroGlow: heroGlow ?? this.heroGlow,
    pageScrim: pageScrim ?? this.pageScrim,
    glowColor: glowColor ?? this.glowColor,
    ensoPrimary: ensoPrimary ?? this.ensoPrimary,
    ensoSurface: ensoSurface ?? this.ensoSurface,
    primaryGradient: primaryGradient ?? this.primaryGradient,
    cardBorderGradient: cardBorderGradient ?? this.cardBorderGradient,
    cardGradient: cardGradient ?? this.cardGradient,
    placeholderGradient: placeholderGradient ?? this.placeholderGradient,
    heroDecoration: heroDecoration ?? this.heroDecoration,
    cardShadows: cardShadows ?? this.cardShadows,
    navigationShadows: navigationShadows ?? this.navigationShadows,
    auroraLayers: auroraLayers ?? this.auroraLayers,
    grainOpacity: grainOpacity ?? this.grainOpacity,
    grainBlendMode: grainBlendMode ?? this.grainBlendMode,
    effects: effects ?? this.effects,
  );
  @override
  UniTokens lerp(covariant UniTokens? other, double t) {
    if (other == null) return this;
    return UniTokens(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surface2: Color.lerp(surface2, other.surface2, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      text: Color.lerp(text, other.text, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentText: Color.lerp(accentText, other.accentText, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      onPrimaryMuted: Color.lerp(onPrimaryMuted, other.onPrimaryMuted, t)!,
      selectedFill: Color.lerp(selectedFill, other.selectedFill, t)!,
      onSelected: Color.lerp(onSelected, other.onSelected, t)!,
      heroText: Color.lerp(heroText, other.heroText, t)!,
      heroMuted: Color.lerp(heroMuted, other.heroMuted, t)!,
      heroGlow: Color.lerp(heroGlow, other.heroGlow, t)!,
      pageScrim: Color.lerp(pageScrim, other.pageScrim, t)!,
      glowColor: Color.lerp(glowColor, other.glowColor, t)!,
      ensoPrimary: Color.lerp(ensoPrimary, other.ensoPrimary, t)!,
      ensoSurface: Color.lerp(ensoSurface, other.ensoSurface, t)!,
      primaryGradient:
          Gradient.lerp(primaryGradient, other.primaryGradient, t)!
              as LinearGradient,
      cardBorderGradient:
          Gradient.lerp(cardBorderGradient, other.cardBorderGradient, t)!
              as LinearGradient,
      cardGradient:
          Gradient.lerp(cardGradient, other.cardGradient, t)! as LinearGradient,
      placeholderGradient:
          Gradient.lerp(placeholderGradient, other.placeholderGradient, t)!
              as LinearGradient,
      heroDecoration: BoxDecoration.lerp(
        heroDecoration,
        other.heroDecoration,
        t,
      )!,
      cardShadows: BoxShadow.lerpList(cardShadows, other.cardShadows, t)!,
      navigationShadows: BoxShadow.lerpList(
        navigationShadows,
        other.navigationShadows,
        t,
      )!,
      auroraLayers: List.generate(
        auroraLayers.length,
        (i) => Gradient.lerp(auroraLayers[i], other.auroraLayers[i], t)!,
      ),
      grainOpacity: grainOpacity + (other.grainOpacity - grainOpacity) * t,
      grainBlendMode: t < .5 ? grainBlendMode : other.grainBlendMode,
      effects: t < .5 ? effects : other.effects,
    );
  }
}

extension UniTokenContext on BuildContext {
  UniTokens get uniTokens =>
      Theme.of(this).extension<UniTokens>() ??
      (Theme.of(this).brightness == Brightness.light
          ? UniTokens.light
          : UniTokens.dark);
}
