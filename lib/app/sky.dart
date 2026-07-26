/// Purpose: Sophie's "sunlight & sky" visual identity. Day mode is golden
/// sunlight; night mode (device dark mode) is a deep blue sky with stars.
/// Provides the two ColorSchemes, the shared hero-card background (a warm sun
/// gradient by day, a starry night gradient after dark), and the star field.
/// Responsibilities: centralize brand colors so every screen adapts to
/// day/night automatically.
/// Dependencies: flutter, dart:math (fixed-seed star placement).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

/// DAY — warm amber & cream. A soft, elegant "golden hour" mood: mandarin/
/// caramel primary on warm greige, honey-gold as the gradient partner (no cool
/// blue — the whole palette stays warm).
final ColorScheme sophieLightScheme = ColorScheme.fromSeed(
  seedColor: const Color(0xFFE0963F), // warm amber (mandarin) → warm neutrals
  brightness: Brightness.light,
).copyWith(
  primary: const Color(0xFFCB7F32), // warm amber / caramel
  onPrimary: const Color(0xFFFFF6EA),
  secondary: const Color(0xFFE3A25A), // honey-gold (warm gradient partner)
  onSecondary: const Color(0xFF3A2400),
  tertiary: const Color(0xFFEFC894), // pale warm sand
  onTertiary: const Color(0xFF3A2400),
  surface: const Color(0xFFF2F0EC), // soft warm-grey card surface
);

/// NIGHT — the blue sky after sundown. Starlit blue primary on deep navy.
final ColorScheme sophieDarkScheme = ColorScheme.fromSeed(
  seedColor: const Color(0xFF1E6FB8),
  brightness: Brightness.dark,
).copyWith(
  primary: const Color(0xFF7FB5EE), // starlit blue
  secondary: const Color(0xFFFFD37A), // warm distant star
  tertiary: const Color(0xFFFFC24D), // sun/star gold
  surface: const Color(0xFF0E1A2B),
);

const Color sophieDayBackground = Color(0xFFE5E3DF); // warm grey (like the ref)
const Color sophieNightBackground = Color(0xFF0A1524); // deep night sky

/// The hero gradient: warm sun by day, deep night sky after dark.
LinearGradient heroGradient(Brightness b) => b == Brightness.dark
    ? const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF0B1E3A), Color(0xFF16406E)],
      )
    : const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFF3DCB4), Color(0xFFD98A3E)], // warm cream → amber
      );

/// Text/icon color that reads on the hero gradient — dark on the bright sun,
/// white on the night sky.
Color heroTextColor(Brightness b) =>
    b == Brightness.dark ? Colors.white : const Color(0xFF2A1E00);

/// A branded hero surface used by the "My Day" and Goals cards: a rounded
/// gradient panel that shows a star field at night.
class HeroCard extends StatelessWidget {
  const HeroCard({
    super.key,
    required this.child,
    this.onTap,
    this.minHeight = 0,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final radius = BorderRadius.circular(20);
    final glow = (brightness == Brightness.dark
            ? const Color(0xFF16406E)
            : const Color(0xFFCB7F32)) // warm amber glow by day
        .withOpacity(0.34);
    final card = Container(
      constraints: BoxConstraints(minHeight: minHeight),
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: heroGradient(brightness),
        boxShadow: [
          BoxShadow(color: glow, blurRadius: 22, offset: const Offset(0, 10)),
        ],
      ),
      child: Stack(
        children: [
          if (brightness == Brightness.dark)
            Positioned.fill(child: _StarField(borderRadius: radius)),
          Padding(padding: const EdgeInsets.all(20), child: child),
        ],
      ),
    );
    if (onTap == null) return card;
    return GestureDetector(onTap: onTap, child: card);
  }
}

/// A quiet scatter of stars, clipped to the card. Positions are fixed (seeded)
/// so they don't flicker on rebuild.
class _StarField extends StatelessWidget {
  const _StarField({required this.borderRadius});
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: borderRadius,
        child: CustomPaint(painter: _StarPainter(), size: Size.infinite),
      );
}

class _StarPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(7); // fixed seed → stable star map
    final paint = Paint();
    for (var i = 0; i < 46; i++) {
      final dx = rnd.nextDouble() * size.width;
      final dy = rnd.nextDouble() * size.height;
      final r = rnd.nextDouble() * 1.3 + 0.4;
      paint.color = Colors.white.withOpacity(0.35 + rnd.nextDouble() * 0.55);
      canvas.drawCircle(Offset(dx, dy), r, paint);
    }
    // A couple of brighter "twinkle" stars with a soft glow.
    final glow = Paint()..color = Colors.white.withOpacity(0.9);
    for (var i = 0; i < 3; i++) {
      final dx = rnd.nextDouble() * size.width;
      final dy = rnd.nextDouble() * size.height * 0.7;
      canvas.drawCircle(Offset(dx, dy), 1.6, glow);
      canvas.drawCircle(Offset(dx, dy), 4,
          Paint()..color = Colors.white.withOpacity(0.12));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
