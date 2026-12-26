import 'package:flutter/material.dart';

// ---------------------------------------------------------------------------
// Brand purple constants (shared with AppTheme, kept local to avoid coupling)
// ---------------------------------------------------------------------------
const Color _kBrandPurple = Color(0xFF5F259F);
const Color _kBrightPurple = Color(0xFF7B2FF7);

/// Represents the visual theme for a category header.
///
/// The header always keeps Dokaan's purple identity as its base.  The
/// [accent] colour is used only as the trailing gradient stop and as the
/// optional radial glow tint — it never replaces purple.
class CategoryHeaderTheme {
  /// The primary (mid) purple gradient colour — always Dokaan purple family.
  final Color primary;

  /// The accent colour introduced as the final gradient stop.
  /// Kept desaturated / blended so it reads as a mood shift, not a rebrand.
  final Color accent;

  /// Soft pastel background for content cards below the header.
  final Color softBackground;

  /// Accent used for content-area highlights (badges, buttons, underlines).
  /// Defaults to [accent] when not specified.
  final Color contentAccent;

  /// Whether the header uses a dark purple gradient.
  /// Always true for current Dokaan categories — kept as a hook for any
  /// future header that might use a light background.
  final bool headerUsesDarkGradient;

  const CategoryHeaderTheme({
    required this.primary,
    required this.accent,
    required this.softBackground,
    Color? contentAccent,
    this.headerUsesDarkGradient = true,
  }) : contentAccent = contentAccent ?? accent;

  // ── Convenience alias ───────────────────────────────────────────────────
  Color get secondary => accent;

  // ── Header foreground colours ───────────────────────────────────────────
  // The header is always a dark-purple gradient → foreground must be white.

  /// Primary text on the purple header (location title, category labels).
  Color get headerPrimaryTextColor =>
      headerUsesDarkGradient ? Colors.white : const Color(0xFF15111A);

  /// Secondary / subtitle text on the purple header (full address line).
  Color get headerSecondaryTextColor => headerUsesDarkGradient
      ? Colors.white.withValues(alpha: 0.88)
      : const Color(0xFF5F5A66);

  /// Icon colour on the purple header (location pin, chevron, bell).
  Color get headerIconColor =>
      headerUsesDarkGradient ? Colors.white : const Color(0xFF15111A);

  /// Selected category label colour (tab bar, on purple header).
  Color get categorySelectedTextColor =>
      headerUsesDarkGradient ? Colors.white : contentAccent;

  /// Unselected category label colour (tab bar, on purple header).
  Color get categoryUnselectedTextColor => headerUsesDarkGradient
      ? Colors.white.withValues(alpha: 0.82)
      : const Color(0xFF4B5563);

  /// Selected tab indicator / underline colour (on purple header).
  Color get selectedIndicatorColor =>
      headerUsesDarkGradient ? Colors.white : contentAccent;

  // ── Backward-compatible aliases ─────────────────────────────────────────
  Color get textColor => headerPrimaryTextColor;
  bool get useDarkText => !headerUsesDarkGradient;
}

/// Returns a [CategoryHeaderTheme] for the given category.
///
/// Design contract:
///   Gradient = [deep-purple, brand-purple, accent]
///   The accent colour is intentionally desaturated so the header always
///   feels Dokaan-purple, not category-coloured.
CategoryHeaderTheme getCategoryHeaderTheme({
  required String categoryName,
  String? categorySlug,
}) {
  final String name = categoryName.toLowerCase();
  final String slug = (categorySlug ?? '').toLowerCase();

  bool matches(List<String> keywords) =>
      keywords.any((kw) => name.contains(kw) || slug.contains(kw));

  // ── Grocery / Fresh / Fruits & Vegetables ──────────────────────────────
  if (matches([
    'grocery',
    'vegetable',
    'fruit',
    'fresh',
    'produce',
    'organic',
    'sabzi',
    'sabji',
    'greens',
    'dals',
    'pulses',
    'rice',
    'atta',
    'flour',
  ])) {
    return const CategoryHeaderTheme(
      primary: _kBrandPurple,
      // muted sage-green accent — reads as nature without overwhelming purple
      accent: Color(0xFF4ADE80),
      softBackground: Color(0xFFECFDF5),
    );
  }

  // ── Baby / Kids / Mother care ──────────────────────────────────────────
  if (matches([
    'baby',
    'kids',
    'child',
    'infant',
    'mother',
    'toddler',
    'diaper',
    'nappy',
    'nursery',
  ])) {
    return const CategoryHeaderTheme(
      primary: _kBrandPurple,
      // soft lilac-pink — stays in the purple family, warm and gentle
      accent: Color(0xFFF0ABFC),
      softBackground: Color(0xFFFAF5FF),
    );
  }

  // ── Beauty / Skincare / Fashion / Cosmetics ────────────────────────────
  if (matches([
    'beauty',
    'perfume',
    'skincare',
    'makeup',
    'cosmetic',
    'fashion',
    'lipstick',
    'serum',
    'lotion',
    'moisturizer',
    'fragrance',
    'haircare',
    'hair care',
    'salon',
  ])) {
    return const CategoryHeaderTheme(
      primary: _kBrandPurple,
      // warm rose-pink accent — feminine mood, muted so purple dominates
      accent: Color(0xFFFB7185),
      softBackground: Color(0xFFFFF1F2),
    );
  }

  // ── Chocolates / Sweets / Confectionery ───────────────────────────────
  if (matches([
    'chocolate',
    'candy',
    'sweet',
    'dessert',
    'cake',
    'brownie',
    'confection',
    'mithai',
    'mithaai',
    'laddoo',
    'barfi',
  ])) {
    return const CategoryHeaderTheme(
      primary: _kBrandPurple,
      // warm amber accent — chocolatey warmth, subtle against purple
      accent: Color(0xFFFBBF24),
      softBackground: Color(0xFFFFFBEB),
    );
  }

  // ── Food / Snacks / Beverages ─────────────────────────────────────────
  if (matches([
    'biscuit',
    'snack',
    'chips',
    'namkeen',
    'cracker',
    'beverage',
    'drink',
    'juice',
    'tea',
    'coffee',
    'noodle',
    'pasta',
    'instant',
    'ready to eat',
    'food',
    'bakery',
    'bread',
  ])) {
    return const CategoryHeaderTheme(
      primary: _kBrandPurple,
      // warm orange accent — appetite-stimulating, muted against deep purple
      accent: Color(0xFFFB923C),
      softBackground: Color(0xFFFFF7ED),
    );
  }

  // ── Electronics / Tech / Gadgets ──────────────────────────────────────
  if (matches([
    'electronic',
    'battery',
    'mobile',
    'phone',
    'laptop',
    'gadget',
    'tech',
    'appliance',
    'device',
    'charger',
    'cable',
    'earphone',
    'headphone',
    'speaker',
    'computer',
    'tablet',
    'camera',
  ])) {
    return const CategoryHeaderTheme(
      primary: _kBrandPurple,
      // cool sky-blue accent — tech precision mood
      accent: Color(0xFF60A5FA),
      softBackground: Color(0xFFEFF6FF),
    );
  }

  // ── Health / Medicine / Wellness / Pharmacy ────────────────────────────
  if (matches([
    'health',
    'medicine',
    'pharma',
    'vitamin',
    'supplement',
    'wellness',
    'medical',
    'drug',
    'capsule',
    'ayurved',
    'ayurvedic',
    'protein',
    'sanitizer',
    'mask',
    'bandage',
    'first aid',
  ])) {
    return const CategoryHeaderTheme(
      primary: _kBrandPurple,
      // teal accent — clinical calm without leaving purple identity
      accent: Color(0xFF2DD4BF),
      softBackground: Color(0xFFF0FDFA),
    );
  }

  // ── Household / Cleaning / Kitchen / Home ─────────────────────────────
  if (matches([
    'household',
    'cleaning',
    'detergent',
    'kitchen',
    'home',
    'disinfect',
    'mop',
    'broom',
    'dish',
    'laundry',
    'floor cleaner',
    'toilet',
    'bathroom',
    'furniture',
    'decor',
    'houseware',
  ])) {
    return const CategoryHeaderTheme(
      primary: _kBrandPurple,
      // soft cornflower-blue accent — fresh and clean feeling
      accent: Color(0xFF93C5FD),
      softBackground: Color(0xFFEFF6FF),
    );
  }

  // ── Default — Dokaan brand purple (All tab / unrecognised categories) ──
  return const CategoryHeaderTheme(
    primary: _kBrandPurple,
    accent: _kBrightPurple,
    softBackground: Color(0xFFF3ECFF),
  );
}
