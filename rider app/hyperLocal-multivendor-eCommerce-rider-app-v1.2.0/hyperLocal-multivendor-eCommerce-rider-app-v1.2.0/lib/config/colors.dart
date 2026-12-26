import 'package:flutter/material.dart';

extension AppColors on ColorScheme {
  // ── Primary violet palette ──────────────────────────────────────────
  static const Color primaryColor = Color(0xFF7C3AED);
  static const Color secondaryColor = Color(0xFF8B5CF6);
  static const Color primaryDark = Color(0xFF5B21B6);
  static const Color primaryLight = Color(0xFFA78BFA);
  static const Color primarySoft = Color(0xFFF5F3FF);

  // ── Light theme surfaces ────────────────────────────────────────────
  static const Color backgroundColor = Color(0xFFFAFAFF);
  static const Color cardColor = Color(0xFFFFFFFF);
  static const Color textColor = Color(0xFF1A0A2E);
  static const Color textSecondaryColor = Color(0xFF6B7280);
  static const Color borderColor = Color(0xFFE5E7EB);
  static const Color cardLightColor = Color(0xFFFFFFFF);
  static const Color cardDarkColor = Color(0xFF1E1633);

  // ── Semantic colors (unchanged) ─────────────────────────────────────
  static const Color errorColor = Color(0xFFD32F2F);
  static const Color successColor = Color(0xFF388E3C);
  static const Color warningColor = Color(0xFFF57C00);

  // ── Dark theme ──────────────────────────────────────────────────────
  static const Color darkPrimaryColor = Color(0xFFA78BFA);
  static const Color darkSecondaryColor = Color(0xFFC4B5FD);
  static const Color darkBackgroundColor = Color(0xFF0F0A1F);
  static const Color darkCardColor = Color(0xFF1E1633);
  static const Color darkTextColor = Color(0xFFFFFFFF);
  static const Color darkTextSecondaryColor = Color(0xFFB4B4B4);
  static const Color darkBorderColor = Color(0xFF3B2A5C);
  static const Color darkErrorColor = Color(0xFFE57373);
  static const Color darkSuccessColor = Color(0xFF64C850);
  static const Color darkWarningColor = Color(0xFFFF783C);

  // ── Accents ─────────────────────────────────────────────────────────
  static const Color accentYellow = Color(0xFFFFD75A);
  static const Color accentOrange = Color(0xFFFF783C);
  static const Color accentGreen = Color(0xFF64C850);
  static const Color accentPurple = Color(0xFFB478FF);
  static const Color accentBlue = Color(0xFFA78BFA); // remapped to lavender

  Color get oppColorChange =>
      brightness == Brightness.dark ? cardLightColor : darkBackgroundColor;
  Color get sameColorChange =>
      brightness == Brightness.dark ? darkBackgroundColor : cardLightColor;
  Color? get ratingColorChange =>
      brightness == Brightness.dark ? Colors.grey[700] : Colors.grey[200];
}
