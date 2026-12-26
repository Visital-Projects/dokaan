import 'package:flutter/material.dart';

/// A widget that renders a rich deep-purple diagonal gradient with a subtle
/// tileable grain-noise overlay, giving the header/splash a premium textured
/// depth without affecting scroll performance (grain is a single composited
/// Image layer, not per-pixel calculation at runtime).
///
/// Usage:
/// ```dart
/// GrainyGradientBackground(
///   child: YourWidget(),
/// )
/// ```
class GrainyGradientBackground extends StatelessWidget {
  const GrainyGradientBackground({
    super.key,
    this.child = const SizedBox.shrink(),
    this.borderRadius,
    this.padding,
    this.colors,
    this.begin = Alignment.topLeft,
    this.end = Alignment.bottomRight,
    this.grainOpacity = 0.035,
    this.showGrain = true,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;

  /// Gradient stop colours. Defaults to brand Deep Purple → PhonePe Purple.
  final List<Color>? colors;
  final AlignmentGeometry begin;
  final AlignmentGeometry end;

  /// Opacity of the grain noise overlay (0.0–1.0). Keep between 0.02–0.06
  /// for a subtle premium feel.
  final double grainOpacity;

  /// Whether to show the grain overlay at all. Set to false for off-white
  /// or light-background areas where grain would be visible.
  final bool showGrain;

  static const List<Color> _defaultColors = [
    Color(0xFF3F0D7A), // Deep Purple
    Color(0xFF5F259F), // PhonePe Purple
    Color(0xFF7B2FF7), // Bright Purple
  ];

  @override
  Widget build(BuildContext context) {
    final effectiveColors = colors ?? _defaultColors;

    Widget content = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: LinearGradient(
          begin: begin,
          end: end,
          colors: effectiveColors,
        ),
      ),
      child: child,
    );

    // Layer the grain on top at very low opacity so it is purely cosmetic
    // and does not clip the child's layout.
    if (showGrain) {
      content = Stack(
        children: [
          content,
          if (borderRadius != null)
            Positioned.fill(
              child: ClipRRect(
                borderRadius: borderRadius!,
                child: _GrainLayer(opacity: grainOpacity),
              ),
            )
          else
            Positioned.fill(
              child: _GrainLayer(opacity: grainOpacity),
            ),
        ],
      );
    }

    return content;
  }
}

/// Internal widget that tiles grain_noise.png at low opacity.
class _GrainLayer extends StatelessWidget {
  const _GrainLayer({required this.opacity});
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Opacity(
        opacity: opacity,
        child: Image.asset(
          'assets/images/textures/grain_noise.png',
          repeat: ImageRepeat.repeat,
          fit: BoxFit.none,
          filterQuality:
              FilterQuality.none, // nearest-neighbour keeps crisp grain
        ),
      ),
    );
  }
}
