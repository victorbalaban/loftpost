import 'package:material_ui/material_ui.dart';

/// Semantic color tokens resolved for the active brightness (Light / Dark)
/// following the Sketch Hand-Drawn (Mobile) aesthetic.
@immutable
class LoftSemanticColors extends ThemeExtension<LoftSemanticColors> {
  const LoftSemanticColors({
    required this.paperBg,
    required this.cardBg,
    required this.postItBg,
    required this.inkPrimary,
    required this.inkHigh,
    required this.inkSecondary,
    required this.inkTertiary,
    required this.inkDisabled,
    required this.inkEmptyIcon,
    required this.inkPlaceholder,
    required this.inkDesktopEmpty,
    required this.borderSketch,
    required this.borderSubtle,
    required this.borderDivider,
    required this.borderInput,
    required this.borderInputSubtle,
    required this.shadowHard,
    required this.surfaceTintSubtle,
    required this.bubbleOutgoing,
    required this.bubbleIncomingSealed,
    required this.mapHudOverlay,
    required this.mapDeckOverlay,
    required this.chatHeaderOverlay,
    required this.markerRed,
    required this.pencilBlue,
    required this.focusRing,
  });

  final Color paperBg;
  final Color cardBg;
  final Color postItBg;
  final Color inkPrimary;
  final Color inkHigh;
  final Color inkSecondary;
  final Color inkTertiary;
  final Color inkDisabled;
  final Color inkEmptyIcon;
  final Color inkPlaceholder;
  final Color inkDesktopEmpty;
  final Color borderSketch;
  final Color borderSubtle;
  final Color borderDivider;
  final Color borderInput;
  final Color borderInputSubtle;
  final Color shadowHard;
  final Color surfaceTintSubtle;
  final Color bubbleOutgoing;
  final Color bubbleIncomingSealed;
  final Color mapHudOverlay;
  final Color mapDeckOverlay;
  final Color chatHeaderOverlay;
  final Color markerRed;
  final Color pencilBlue;
  final Color focusRing;

  static const LoftSemanticColors light = LoftSemanticColors(
    paperBg: AppColors.paperLight,
    cardBg: AppColors.cardLight,
    postItBg: AppColors.postItLight,
    inkPrimary: AppColors.pencilBlack,
    inkHigh: Color(0xE62D2D2D),
    inkSecondary: Color(0xFF4A4A4A),
    inkTertiary: Color(0xFF595959),
    inkDisabled: Color(0xFF737373),
    inkEmptyIcon: Color(0x992D2D2D),
    inkPlaceholder: Color(0xFF6B6B6B),
    inkDesktopEmpty: Color(0x732D2D2D),
    borderSketch: AppColors.pencilBlack,
    borderSubtle: Color(0x332D2D2D),
    borderDivider: Color(0x262D2D2D),
    borderInput: AppColors.pencilBlack,
    borderInputSubtle: Color(0x662D2D2D),
    shadowHard: AppColors.pencilBlack,
    surfaceTintSubtle: Color(0x0D2D2D2D),
    bubbleOutgoing: AppColors.postItLight,
    bubbleIncomingSealed: Color(0xFFEBF3FF),
    mapHudOverlay: Color(0xF2FDFBF7),
    mapDeckOverlay: Color(0xF7FFFFFF),
    chatHeaderOverlay: Color(0xF2FDFBF7),
    markerRed: AppColors.markerRedLight,
    pencilBlue: AppColors.pencilBlueLight,
    focusRing: AppColors.pencilBlueLight,
  );

  static const LoftSemanticColors dark = LoftSemanticColors(
    paperBg: AppColors.paperDark,
    cardBg: AppColors.cardDark,
    postItBg: AppColors.postItDark,
    inkPrimary: AppColors.chalkWhite,
    inkHigh: Color(0xE6F5F0E6),
    inkSecondary: Color(0xFFCEC7B8),
    inkTertiary: Color(0xFFA8A092),
    inkDisabled: Color(0xFF8C8579),
    inkEmptyIcon: Color(0x99F5F0E6),
    inkPlaceholder: Color(0xFF9C9588),
    inkDesktopEmpty: Color(0x73F5F0E6),
    borderSketch: Color(0xFFD6CFC2),
    borderSubtle: Color(0x40D6CFC2),
    borderDivider: Color(0x2ED6CFC2),
    borderInput: Color(0xFFD6CFC2),
    borderInputSubtle: Color(0x66D6CFC2),
    shadowHard: Color(0xFF0A0908),
    surfaceTintSubtle: Color(0x12F5F0E6),
    bubbleOutgoing: AppColors.postItDark,
    bubbleIncomingSealed: Color(0xFF1E2B3D),
    mapHudOverlay: Color(0xF21A1917),
    mapDeckOverlay: Color(0xF7262421),
    chatHeaderOverlay: Color(0xF21A1917),
    markerRed: AppColors.markerRedDark,
    pencilBlue: AppColors.pencilBlueDark,
    focusRing: AppColors.pencilBlueDark,
  );

  @override
  LoftSemanticColors copyWith({
    Color? paperBg,
    Color? cardBg,
    Color? postItBg,
    Color? inkPrimary,
    Color? inkHigh,
    Color? inkSecondary,
    Color? inkTertiary,
    Color? inkDisabled,
    Color? inkEmptyIcon,
    Color? inkPlaceholder,
    Color? inkDesktopEmpty,
    Color? borderSketch,
    Color? borderSubtle,
    Color? borderDivider,
    Color? borderInput,
    Color? borderInputSubtle,
    Color? shadowHard,
    Color? surfaceTintSubtle,
    Color? bubbleOutgoing,
    Color? bubbleIncomingSealed,
    Color? mapHudOverlay,
    Color? mapDeckOverlay,
    Color? chatHeaderOverlay,
    Color? markerRed,
    Color? pencilBlue,
    Color? focusRing,
  }) {
    return LoftSemanticColors(
      paperBg: paperBg ?? this.paperBg,
      cardBg: cardBg ?? this.cardBg,
      postItBg: postItBg ?? this.postItBg,
      inkPrimary: inkPrimary ?? this.inkPrimary,
      inkHigh: inkHigh ?? this.inkHigh,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      inkTertiary: inkTertiary ?? this.inkTertiary,
      inkDisabled: inkDisabled ?? this.inkDisabled,
      inkEmptyIcon: inkEmptyIcon ?? this.inkEmptyIcon,
      inkPlaceholder: inkPlaceholder ?? this.inkPlaceholder,
      inkDesktopEmpty: inkDesktopEmpty ?? this.inkDesktopEmpty,
      borderSketch: borderSketch ?? this.borderSketch,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      borderDivider: borderDivider ?? this.borderDivider,
      borderInput: borderInput ?? this.borderInput,
      borderInputSubtle: borderInputSubtle ?? this.borderInputSubtle,
      shadowHard: shadowHard ?? this.shadowHard,
      surfaceTintSubtle: surfaceTintSubtle ?? this.surfaceTintSubtle,
      bubbleOutgoing: bubbleOutgoing ?? this.bubbleOutgoing,
      bubbleIncomingSealed: bubbleIncomingSealed ?? this.bubbleIncomingSealed,
      mapHudOverlay: mapHudOverlay ?? this.mapHudOverlay,
      mapDeckOverlay: mapDeckOverlay ?? this.mapDeckOverlay,
      chatHeaderOverlay: chatHeaderOverlay ?? this.chatHeaderOverlay,
      markerRed: markerRed ?? this.markerRed,
      pencilBlue: pencilBlue ?? this.pencilBlue,
      focusRing: focusRing ?? this.focusRing,
    );
  }

  @override
  LoftSemanticColors lerp(covariant ThemeExtension<LoftSemanticColors>? other, double t) {
    if (other is! LoftSemanticColors) return this;
    return LoftSemanticColors(
      paperBg: Color.lerp(paperBg, other.paperBg, t)!,
      cardBg: Color.lerp(cardBg, other.cardBg, t)!,
      postItBg: Color.lerp(postItBg, other.postItBg, t)!,
      inkPrimary: Color.lerp(inkPrimary, other.inkPrimary, t)!,
      inkHigh: Color.lerp(inkHigh, other.inkHigh, t)!,
      inkSecondary: Color.lerp(inkSecondary, other.inkSecondary, t)!,
      inkTertiary: Color.lerp(inkTertiary, other.inkTertiary, t)!,
      inkDisabled: Color.lerp(inkDisabled, other.inkDisabled, t)!,
      inkEmptyIcon: Color.lerp(inkEmptyIcon, other.inkEmptyIcon, t)!,
      inkPlaceholder: Color.lerp(inkPlaceholder, other.inkPlaceholder, t)!,
      inkDesktopEmpty: Color.lerp(inkDesktopEmpty, other.inkDesktopEmpty, t)!,
      borderSketch: Color.lerp(borderSketch, other.borderSketch, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      borderDivider: Color.lerp(borderDivider, other.borderDivider, t)!,
      borderInput: Color.lerp(borderInput, other.borderInput, t)!,
      borderInputSubtle: Color.lerp(borderInputSubtle, other.borderInputSubtle, t)!,
      shadowHard: Color.lerp(shadowHard, other.shadowHard, t)!,
      surfaceTintSubtle: Color.lerp(surfaceTintSubtle, other.surfaceTintSubtle, t)!,
      bubbleOutgoing: Color.lerp(bubbleOutgoing, other.bubbleOutgoing, t)!,
      bubbleIncomingSealed: Color.lerp(bubbleIncomingSealed, other.bubbleIncomingSealed, t)!,
      mapHudOverlay: Color.lerp(mapHudOverlay, other.mapHudOverlay, t)!,
      mapDeckOverlay: Color.lerp(mapDeckOverlay, other.mapDeckOverlay, t)!,
      chatHeaderOverlay: Color.lerp(chatHeaderOverlay, other.chatHeaderOverlay, t)!,
      markerRed: Color.lerp(markerRed, other.markerRed, t)!,
      pencilBlue: Color.lerp(pencilBlue, other.pencilBlue, t)!,
      focusRing: Color.lerp(focusRing, other.focusRing, t)!,
    );
  }
}

/// Centralized color palette for Loftpost (Sketch Hand-Drawn Mobile).
class AppColors {
  const AppColors._();

  /// Resolves the active [LoftSemanticColors] from [BuildContext].
  static LoftSemanticColors of(BuildContext context) {
    final ext = Theme.of(context).extension<LoftSemanticColors>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark
        ? LoftSemanticColors.dark
        : LoftSemanticColors.light;
  }

  // Sketch Hand-Drawn Core Tokens (Light & Dark)
  static const Color paperLight = Color(0xFFFDFBF7);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color postItLight = Color(0xFFFFF9C4);
  static const Color pencilBlack = Color(0xFF2D2D2D);
  static const Color markerRedBright = Color(0xFFFF4D4D);
  static const Color markerRedLight = Color(0xFFC92A2A); // >= 4.5:1 with white text
  static const Color pencilBlueLight = Color(0xFF2D5DA1); // >= 4.5:1 with white text

  static const Color paperDark = Color(0xFF1A1917);
  static const Color cardDark = Color(0xFF262421);
  static const Color postItDark = Color(0xFF3B351E);
  static const Color chalkWhite = Color(0xFFF5F0E6);
  static const Color markerRedDark = Color(0xFFFF6B6B); // >= 4.5:1 with #1A1917 text
  static const Color pencilBlueDark = Color(0xFF74A8F7); // >= 4.5:1 with #1A1917 text

  // Legacy-named semantic aliases mapped to Sketch Hand-Drawn defaults
  static const Color navySurface = paperDark;
  static const Color slateCard = cardDark;
  static const Color amberAccent = markerRedDark;
  static const Color tealFlight = pencilBlueDark;
  static const Color inkMuted = Color(0xFFA8A092);
  static const Color transparent = Color(0x00000000);

  // Semantic Chat Bubble Surfaces (dark defaults)
  static const Color bubbleOutgoing = postItDark;
  static const Color bubbleIncomingSealed = Color(0xFF1E2B3D);

  // Ink & Opacity Hierarchy (dark defaults for static contexts)
  static const Color inkPrimary = chalkWhite;
  static const Color inkHigh = Color(0xE6F5F0E6);
  static const Color inkSecondary = Color(0xFFCEC7B8);
  static const Color inkTertiary = Color(0xFFA8A092);
  static const Color inkDisabled = Color(0xFF8C8579);
  static const Color inkEmptyIcon = Color(0x99F5F0E6);
  static const Color inkPlaceholder = Color(0xFF9C9588);
  static const Color inkDesktopEmpty = Color(0x73F5F0E6);

  // Translucent Overlays & Borders (dark defaults)
  static const Color mapHudOverlay = Color(0xF21A1917);
  static const Color mapDeckOverlay = Color(0xF7262421);
  static const Color chatHeaderOverlay = Color(0xF21A1917);
  static const Color surfaceTintSubtle = Color(0x12F5F0E6);
  static const Color borderSubtle = Color(0x40D6CFC2);
  static const Color borderDivider = Color(0x2ED6CFC2);
  static const Color borderInput = Color(0xFFD6CFC2);
  static const Color borderInputSubtle = Color(0x66D6CFC2);

  // Pigeon Avatar Palette (sketch-friendly accent + background pairs)
  static const Color avatarAmberAccent = Color(0xFFB45309);
  static const Color avatarAmberBg = Color(0xFFFEF3C7);

  static const Color avatarTealAccent = Color(0xFF0F766E);
  static const Color avatarTealBg = Color(0xFFCCFBF1);

  static const Color avatarVioletAccent = Color(0xFF6D28D9);
  static const Color avatarVioletBg = Color(0xFFEDE9FE);

  static const Color avatarBlueAccent = Color(0xFF2D5DA1);
  static const Color avatarBlueBg = Color(0xFFDBEAFE);

  static const Color avatarEmeraldAccent = Color(0xFF047857);
  static const Color avatarEmeraldBg = Color(0xFFD1FAE5);

  static const Color avatarPinkAccent = Color(0xFFBE185D);
  static const Color avatarPinkBg = Color(0xFFFCE7F3);

  static const Color avatarRoseAccent = Color(0xFFC92A2A);
  static const Color avatarRoseBg = Color(0xFFFFE4E6);

  static const Color avatarSkyAccent = Color(0xFF0369A1);
  static const Color avatarSkyBg = Color(0xFFE0F2FE);
}
