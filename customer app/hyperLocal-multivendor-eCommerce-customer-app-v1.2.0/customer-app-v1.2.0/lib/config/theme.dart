import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

class AppTheme {
  /// App main color — PhonePe-inspired Purple
  static const Color primaryColor = Color(0xFF5F259F);
  static const Color primaryDark = Color(0xFF3F0D7A);
  static const Color primaryLight = Color(0xFF7B2FF7);
  static const Color primarySoft = Color(0xFFF3ECFF);
  static const Color primarySoftDark = Color(0xFF2D1B50);
  static Color primaryVariant = primaryColor.withValues(alpha: 0.85);

  static Color lightFontColor = Colors.black;
  static Color darkFontColor = Colors.white;

  /// Light Theme Colors
  static const Color mainLightBackgroundColor = Colors.white;
  static Color mainLightBackgroundColor2 = Colors.grey.shade200;
  static const Color mainLightContainerBgColor = Color(0xFFFAF8FF);
  static const Color lightSecondary = Color(0xFFE0E0E0);
  static const Color lightTertiary = Color(0xFF15111A);
  static Color lightProductCardColor = Colors.white;
  static const Color lightSubCategoryCardColor = Color(0xFFF3ECFF);
  static const Color lightOutline = Color(0xFFE8DDF8);
  static const Color lightOutlineVariant = Color(0xFFD5C9F0);

  /// Dark Theme Colors
  static const Color mainDarkBackgroundColor = Color(0xFF0D1117);
  static const Color mainDarkContainerBgColor = Color(0xFF151515);
  static const Color darkSubCategoryCardColor = Color(0xFF161B22);
  static const Color darkExtraCardColor = Color(0xFF30363D);
  static const Color darkTertiary = Color(0xFFCCCBCB);

  static Color darkProductCardColor = Color(0xFF161B22);
  static Color darkOutline = Colors.grey.shade700;
  static Color darkOutlineVariant = Colors.grey.withValues(alpha: 0.5);

  /// Typography
  static const String fontFamily = 'LexendDeca';

  /// Messages Color
  static const Color errorColor = Colors.red;
  static const Color successColor = Colors.green;
  static const Color warningColor = Colors.orangeAccent;

  /// Rating Star color
  static const Color ratingStarColor = Color(0xFFEEAB18);
  static const IconData ratingStarIcon = TablerIcons.star;
  static const IconData ratingStarIconFilled = TablerIcons.star_filled;
  static const IconData ratingStarIconHalfFilled = TablerIcons.star_half_filled;

  /// Delivery Time Widget Color — soft lavender
  static const Color deliveryTimeWidgetColor = Color(0xFFEDE9FE);

  /// Discount Card Color — deep violet
  static const Color discountCardColor = Color(0xFF4C1D95);

  /// Coupon Card Colors
  static Color couponShadeColor = const Color(0xFFF3ECFF);
  static Color couponCollectBgColor = primaryColor.withValues(alpha: 0.1);

  /// Light Theme
  static ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: const Color(0xFFFAF8FF),
    colorScheme: ColorScheme.light(
      surface: mainLightBackgroundColor,
      surfaceContainer: mainLightBackgroundColor2,
      primary: mainLightContainerBgColor,
      onPrimary: lightProductCardColor,
      onSecondary: lightSubCategoryCardColor,
      secondary: lightSecondary,
      tertiary: lightTertiary,
      outline: lightOutline,
      outlineVariant: lightOutlineVariant,
      onSecondaryContainer: Colors.grey[700],
    ),
    fontFamily: AppTheme.fontFamily,
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: primaryColor,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: primaryColor,
      foregroundColor: Colors.white,
    ),
    chipTheme: ChipThemeData(
      selectedColor: primaryColor,
      labelStyle: const TextStyle(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: mainLightBackgroundColor,
      foregroundColor: lightTertiary,
      elevation: 0,
      scrolledUnderElevation: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      focusedBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: primaryColor, width: 2),
        borderRadius: BorderRadius.circular(12),
      ),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: lightOutline, width: 1),
        borderRadius: BorderRadius.circular(12),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.all(lightTertiary),
      ),
    ),
  );

  /// Dark Theme
  static ThemeData darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: mainDarkBackgroundColor,
    colorScheme: ColorScheme.dark(
      primary: Colors.grey.shade900,
      onPrimary: darkProductCardColor,
      onSecondary: darkSubCategoryCardColor,
      secondary: darkExtraCardColor,
      surface: Color(0xFF0D1117),
      surfaceContainer: mainDarkContainerBgColor,
      tertiary: darkTertiary,
      outline: darkOutline,
      outlineVariant: darkOutlineVariant,
      onSecondaryContainer: Colors.white54,
    ),
    fontFamily: AppTheme.fontFamily,
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: primaryColor,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: primaryColor,
      foregroundColor: Colors.white,
    ),
    chipTheme: ChipThemeData(
      selectedColor: primaryColor,
      labelStyle: const TextStyle(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: const Color(0xFF0D1117),
      foregroundColor: darkTertiary,
      elevation: 0,
      scrolledUnderElevation: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      focusedBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: primaryColor, width: 2),
        borderRadius: BorderRadius.circular(12),
      ),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: darkOutline, width: 1),
        borderRadius: BorderRadius.circular(12),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.all(darkTertiary),
      ),
    ),
  );
}
