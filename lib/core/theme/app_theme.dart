import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_typography.dart';

export 'app_colors.dart';
export 'app_typography.dart';

/// Centralized spacing tokens for Loftpost.
class AppSpacing {
  const AppSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
}

/// Centralized border radius tokens for Loftpost using Sketch Hand-Drawn
/// wobbly asymmetric corner radii.
class AppRadii {
  const AppRadii._();

  static const double xs = 4;
  static const double sm = 8;
  static const double smMd = 10;
  static const double md = 12;
  static const double mdLg = 14;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double pill = 999;

  // Wobbly asymmetric radii (unique per corner: 15/25/20/10 etc.)
  static const BorderRadius progress = BorderRadius.only(
    topLeft: Radius.circular(6),
    topRight: Radius.circular(10),
    bottomRight: Radius.circular(8),
    bottomLeft: Radius.circular(5),
  );

  static const BorderRadius iconBadge = BorderRadius.only(
    topLeft: Radius.circular(10),
    topRight: Radius.circular(14),
    bottomRight: Radius.circular(11),
    bottomLeft: Radius.circular(8),
  );

  static const BorderRadius input = BorderRadius.only(
    topLeft: Radius.circular(12),
    topRight: Radius.circular(18),
    bottomRight: Radius.circular(14),
    bottomLeft: Radius.circular(10),
  );

  static const BorderRadius callout = BorderRadius.only(
    topLeft: Radius.circular(14),
    topRight: Radius.circular(22),
    bottomRight: Radius.circular(16),
    bottomLeft: Radius.circular(11),
  );

  static const BorderRadius card = BorderRadius.only(
    topLeft: Radius.circular(15),
    topRight: Radius.circular(25),
    bottomRight: Radius.circular(20),
    bottomLeft: Radius.circular(10),
  );

  static const BorderRadius composer = BorderRadius.only(
    topLeft: Radius.circular(18),
    topRight: Radius.circular(26),
    bottomRight: Radius.circular(20),
    bottomLeft: Radius.circular(16),
  );

  static final BorderRadius pillRadius = BorderRadius.circular(pill);

  static const BorderRadius sheetTop = BorderRadius.only(
    topLeft: Radius.circular(20),
    topRight: Radius.circular(28),
  );

  static BorderRadius chatBubble({required bool isMine}) => BorderRadius.only(
        topLeft: Radius.circular(isMine ? 18 : 14),
        topRight: Radius.circular(isMine ? 14 : 22),
        bottomLeft: Radius.circular(isMine ? 20 : xs),
        bottomRight: Radius.circular(isMine ? xs : 18),
      );
}

/// Centralized hard-offset sketch shadows (zero blur).
class AppShadows {
  const AppShadows._();

  static List<BoxShadow> hardOffset(
    BuildContext context, {
    Offset offset = const Offset(4, 4),
  }) {
    final semantic = AppColors.of(context);
    return [
      BoxShadow(
        color: semantic.shadowHard,
        offset: offset,
        blurRadius: 0,
        spreadRadius: 0,
      ),
    ];
  }

  static List<BoxShadow> hardOffsetSmall(BuildContext context) =>
      hardOffset(context, offset: const Offset(2, 2));
}

/// Sketch Hand-Drawn (Mobile) theme supporting both Light (warm paper)
/// and Dark (chalkboard sketchpad) modes.
class AppTheme {
  const AppTheme._();

  static const double borderWidth = 2.0;
  static const double focusBorderWidth = 2.5;

  /// Shared sketch card decoration with wobbly radius, crisp solid border,
  /// and hard offset shadow.
  static BoxDecoration sketchBox(
    BuildContext context, {
    Color? color,
    Color? borderColor,
    BorderRadius? borderRadius,
    bool withShadow = true,
    Offset shadowOffset = const Offset(4, 4),
    double width = borderWidth,
  }) {
    final semantic = AppColors.of(context);
    return BoxDecoration(
      color: color ?? semantic.cardBg,
      borderRadius: borderRadius ?? AppRadii.card,
      border: Border.all(
        color: borderColor ?? semantic.borderSketch,
        width: width,
      ),
      boxShadow: withShadow
          ? AppShadows.hardOffset(context, offset: shadowOffset)
          : null,
    );
  }

  static ThemeData light() => _buildTheme(
        brightness: Brightness.light,
        semantic: LoftSemanticColors.light,
      );

  static ThemeData dark() => _buildTheme(
        brightness: Brightness.dark,
        semantic: LoftSemanticColors.dark,
      );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required LoftSemanticColors semantic,
  }) {
    final isDark = brightness == Brightness.dark;
    final primary = semantic.markerRed;
    final secondary = semantic.pencilBlue;
    final onPrimary = isDark ? AppColors.paperDark : Colors.white;
    final onSecondary = isDark ? AppColors.paperDark : Colors.white;
    final error = isDark ? const Color(0xFFFF8787) : const Color(0xFFB91C1C);
    final onError = isDark ? AppColors.paperDark : Colors.white;

    final scheme = ColorScheme(
      brightness: brightness,
      primary: primary,
      onPrimary: onPrimary,
      primaryContainer: semantic.postItBg,
      onPrimaryContainer: semantic.inkPrimary,
      secondary: secondary,
      onSecondary: onSecondary,
      secondaryContainer: semantic.bubbleIncomingSealed,
      onSecondaryContainer: semantic.inkPrimary,
      tertiary: AppColors.markerRedBright,
      onTertiary: Colors.white,
      error: error,
      onError: onError,
      surface: semantic.paperBg,
      onSurface: semantic.inkPrimary,
      surfaceContainerHighest: semantic.cardBg,
      onSurfaceVariant: semantic.inkSecondary,
      outline: semantic.borderSketch,
      outlineVariant: semantic.borderSubtle,
      shadow: semantic.shadowHard,
    );

    final textTheme = AppTypography.textTheme(scheme, semantic);

    OutlinedBorder sketchShape([BorderRadius radius = AppRadii.input]) =>
        RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: semantic.borderSketch, width: borderWidth),
        );

    WidgetStateProperty<OutlinedBorder?> focusAwareShape(
      BorderRadius radius,
    ) =>
        WidgetStateProperty.resolveWith((states) {
          final focused = states.contains(WidgetState.focused);
          return RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color: focused ? semantic.focusRing : semantic.borderSketch,
              width: focused ? focusBorderWidth : borderWidth,
            ),
          );
        });

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: semantic.paperBg,
      focusColor: semantic.focusRing.withValues(alpha: 0.22),
      hoverColor: semantic.surfaceTintSubtle,
      splashColor: semantic.pencilBlue.withValues(alpha: 0.12),
      dividerColor: semantic.borderDivider,
      extensions: [semantic],
      cardTheme: CardThemeData(
        color: semantic.cardBg,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: sketchShape(AppRadii.card),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: semantic.paperBg,
        foregroundColor: semantic.inkPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: semantic.cardBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.sheetTop,
          side: BorderSide(color: semantic.borderSketch, width: borderWidth),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: semantic.cardBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: sketchShape(AppRadii.card),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: semantic.inkPrimary,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: semantic.paperBg,
        ),
        shape: sketchShape(AppRadii.input),
        behavior: SnackBarBehavior.floating,
      ),
      dividerTheme: DividerThemeData(
        color: semantic.borderDivider,
        thickness: 1.5,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: semantic.cardBg,
        hintStyle: textTheme.bodyMedium?.copyWith(color: semantic.inkPlaceholder),
        labelStyle: textTheme.bodyMedium?.copyWith(color: semantic.inkSecondary),
        border: OutlineInputBorder(
          borderRadius: AppRadii.input,
          borderSide: BorderSide(
            color: semantic.borderInput,
            width: borderWidth,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadii.input,
          borderSide: BorderSide(
            color: semantic.borderInput,
            width: borderWidth,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadii.input,
          borderSide: BorderSide(
            color: semantic.focusRing,
            width: focusBorderWidth,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadii.input,
          borderSide: BorderSide(color: error, width: borderWidth),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadii.input,
          borderSide: BorderSide(color: error, width: focusBorderWidth),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return semantic.borderSubtle;
            }
            return primary;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return semantic.inkDisabled;
            }
            return onPrimary;
          }),
          elevation: const WidgetStatePropertyAll(0),
          shape: focusAwareShape(AppRadii.input),
          textStyle: WidgetStatePropertyAll(
            textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
          backgroundColor: WidgetStatePropertyAll(semantic.cardBg),
          foregroundColor: WidgetStatePropertyAll(semantic.inkPrimary),
          elevation: const WidgetStatePropertyAll(0),
          shape: focusAwareShape(AppRadii.input),
          textStyle: WidgetStatePropertyAll(
            textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
          backgroundColor: WidgetStatePropertyAll(semantic.cardBg),
          foregroundColor: WidgetStatePropertyAll(semantic.inkPrimary),
          shape: focusAwareShape(AppRadii.input),
          textStyle: WidgetStatePropertyAll(
            textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          foregroundColor: WidgetStatePropertyAll(secondary),
          shape: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.focused)) {
              return RoundedRectangleBorder(
                borderRadius: AppRadii.input,
                side: BorderSide(
                  color: semantic.focusRing,
                  width: borderWidth,
                ),
              );
            }
            return RoundedRectangleBorder(borderRadius: AppRadii.input);
          }),
          textStyle: WidgetStatePropertyAll(
            textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          foregroundColor: WidgetStatePropertyAll(semantic.inkPrimary),
          shape: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.focused)) {
              return RoundedRectangleBorder(
                borderRadius: AppRadii.iconBadge,
                side: BorderSide(
                  color: semantic.focusRing,
                  width: borderWidth,
                ),
              );
            }
            return RoundedRectangleBorder(borderRadius: AppRadii.iconBadge);
          }),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: semantic.cardBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: semantic.postItBg,
        indicatorShape: sketchShape(AppRadii.iconBadge),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textTheme.labelMedium?.copyWith(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? semantic.inkPrimary : semantic.inkSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? semantic.inkPrimary : semantic.inkSecondary,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: semantic.cardBg,
        indicatorColor: semantic.postItBg,
        indicatorShape: sketchShape(AppRadii.iconBadge),
        selectedLabelTextStyle: textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: semantic.inkPrimary,
        ),
        unselectedLabelTextStyle: textTheme.labelMedium?.copyWith(
          color: semantic.inkSecondary,
        ),
        selectedIconTheme: IconThemeData(color: semantic.inkPrimary),
        unselectedIconTheme: IconThemeData(color: semantic.inkSecondary),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 44)),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return semantic.postItBg;
            }
            return semantic.cardBg;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return semantic.inkDisabled;
            }
            return semantic.inkPrimary;
          }),
          side: WidgetStateProperty.resolveWith((states) {
            final focused = states.contains(WidgetState.focused);
            return BorderSide(
              color: focused ? semantic.focusRing : semantic.borderSketch,
              width: focused ? focusBorderWidth : borderWidth,
            );
          }),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: AppRadii.input),
          ),
          textStyle: WidgetStatePropertyAll(
            textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}
