import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Centralized typography helpers and semantic text styles for Sketch Hand-Drawn.
class AppTypography {
  const AppTypography._();

  static const String titleFontFamily = 'Shantell Sans';
  static const String headingFontFamily = 'Kalam';
  static const String bodyFontFamily = 'Patrick Hand';
  static const List<String> fontFallback = [
    'Chalkboard SE',
    'Comic Sans MS',
    'sans-serif',
  ];

  /// Applies [titleFontFamily] (weight 500) to a base text style for the "Loftpost" brand title.
  static TextStyle appTitle([TextStyle? base]) => (base ?? const TextStyle())
      .copyWith(
        fontFamily: titleFontFamily,
        fontFamilyFallback: fontFallback,
        fontWeight: FontWeight.w500,
      );

  /// Builds the Material 3 [TextTheme] pairing Kalam (headings) and Patrick Hand (body).
  static TextTheme textTheme(
    ColorScheme scheme,
    LoftSemanticColors semantic,
  ) {
    TextStyle heading(double size, {FontWeight weight = FontWeight.w700}) =>
        TextStyle(
          fontFamily: headingFontFamily,
          fontFamilyFallback: fontFallback,
          fontSize: size,
          fontWeight: weight,
          color: semantic.inkPrimary,
          letterSpacing: 0.1,
        );

    TextStyle body(double size, {FontWeight weight = FontWeight.w400}) =>
        TextStyle(
          fontFamily: bodyFontFamily,
          fontFamilyFallback: fontFallback,
          fontSize: size,
          fontWeight: weight,
          color: semantic.inkPrimary,
          letterSpacing: 0.15,
        );

    return TextTheme(
      displaySmall: heading(34),
      headlineMedium: heading(28),
      headlineSmall: heading(24),
      titleLarge: heading(22),
      titleMedium: heading(18),
      titleSmall: heading(16),
      bodyLarge: body(17),
      bodyMedium: body(15),
      bodySmall: body(13.5),
      labelLarge: body(16, weight: FontWeight.w600),
      labelMedium: body(13.5, weight: FontWeight.w600),
      labelSmall: body(12),
    );
  }

  // Fixed semantic styles
  static const TextStyle demoBanner = TextStyle(
    fontFamily: bodyFontFamily,
    fontFamilyFallback: fontFallback,
    fontSize: 13.5,
  );

  static const TextStyle demoNotice = TextStyle(
    fontFamily: bodyFontFamily,
    fontFamilyFallback: fontFallback,
    fontSize: 14,
    fontWeight: FontWeight.w600,
  );

  static TextStyle helperBody(BuildContext context) => TextStyle(
        fontFamily: bodyFontFamily,
        fontFamilyFallback: fontFallback,
        color: AppColors.of(context).inkSecondary,
        height: 1.45,
      );

  static TextStyle mutedText(BuildContext context) => TextStyle(
        fontFamily: bodyFontFamily,
        fontFamilyFallback: fontFallback,
        color: AppColors.of(context).inkTertiary,
      );

  // Context-aware TextTheme derivations
  static TextStyle? boldHeadlineSmall(BuildContext context) =>
      Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          );

  static TextStyle? boldTitleLarge(BuildContext context) =>
      Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          );

  static TextStyle? boldTitleMedium(BuildContext context) =>
      Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          );

  static TextStyle? semiBoldTitleLarge(BuildContext context) =>
      Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          );

  static TextStyle? semiBoldTitleMedium(BuildContext context) =>
      Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          );

  static TextStyle? semiBoldTitleSmall(BuildContext context) =>
      Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          );

  static TextStyle? boldLabelSmall(BuildContext context, {Color? color}) =>
      Theme.of(context).textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: color,
          );

  static TextStyle? highBodyMedium(BuildContext context) =>
      Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.of(context).inkHigh,
          );

  static TextStyle? secondaryBodyMedium(BuildContext context) =>
      Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.of(context).inkSecondary,
          );

  static TextStyle? secondaryBodySmall(BuildContext context) =>
      Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.of(context).inkSecondary,
          );

  static TextStyle? secondaryLabelSmall(BuildContext context) =>
      Theme.of(context).textTheme.labelSmall?.copyWith(
            color: AppColors.of(context).inkSecondary,
          );

  static TextStyle? mutedBodyMedium(BuildContext context) =>
      Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.of(context).inkTertiary,
          );

  static TextStyle? mutedBodySmall(BuildContext context) =>
      Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.of(context).inkTertiary,
          );

  static TextStyle? mutedLabelSmall(BuildContext context) =>
      Theme.of(context).textTheme.labelSmall?.copyWith(
            color: AppColors.of(context).inkTertiary,
          );

  static TextStyle? placeholderBodySmall(BuildContext context) =>
      Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.of(context).inkPlaceholder,
            fontStyle: FontStyle.italic,
          );

  static TextStyle? microLabel(BuildContext context, {Color? color}) =>
      Theme.of(context).textTheme.labelSmall?.copyWith(
            fontSize: 11,
            color: color ?? AppColors.of(context).inkSecondary,
          );

  static TextStyle? chatBubbleBody(BuildContext context) =>
      Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.35);

  static TextStyle? chatBubbleTimestamp(BuildContext context) =>
      Theme.of(context).textTheme.labelSmall?.copyWith(
            color: AppColors.of(context).inkDisabled,
            fontSize: 11.5,
          );

  // Status & Form Feedback
  static TextStyle errorBody(ColorScheme scheme) => TextStyle(
        fontFamily: bodyFontFamily,
        fontFamilyFallback: fontFallback,
        color: scheme.error,
      );

  static TextStyle secondaryBody(ColorScheme scheme) => TextStyle(
        fontFamily: bodyFontFamily,
        fontFamilyFallback: fontFallback,
        color: scheme.secondary,
      );

  static TextStyle errorCaption(ColorScheme scheme) => TextStyle(
        fontFamily: bodyFontFamily,
        fontFamilyFallback: fontFallback,
        color: scheme.error,
        fontSize: 13.5,
      );

  static TextStyle secondaryCaption(ColorScheme scheme) => TextStyle(
        fontFamily: bodyFontFamily,
        fontFamilyFallback: fontFallback,
        color: scheme.secondary,
        fontSize: 13.5,
      );

  static TextStyle errorSmall(ColorScheme scheme) => TextStyle(
        fontFamily: bodyFontFamily,
        fontFamilyFallback: fontFallback,
        color: scheme.error,
        fontSize: 12.5,
      );

  static TextStyle secondarySmall(ColorScheme scheme) => TextStyle(
        fontFamily: bodyFontFamily,
        fontFamilyFallback: fontFallback,
        color: scheme.secondary,
        fontSize: 12.5,
      );

  static TextStyle captionSmall(BuildContext context, {Color? color}) =>
      TextStyle(
        fontFamily: bodyFontFamily,
        fontFamilyFallback: fontFallback,
        color: color ?? AppColors.of(context).inkTertiary,
        fontSize: 12.5,
      );

  // Dynamic Avatar Typography
  static TextStyle avatarInitial(double radius, Color color) => TextStyle(
        fontFamily: headingFontFamily,
        fontFamilyFallback: fontFallback,
        color: color,
        fontWeight: FontWeight.w700,
        fontSize: radius * 0.72,
      );

  static TextStyle avatarEmoji(double radius) => TextStyle(
        fontSize: radius * 0.95,
        height: 1.0,
      );
}
