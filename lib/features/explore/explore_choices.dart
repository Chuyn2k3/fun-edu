import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../explore/geography_level.dart';
import '../../ui/theme/depth.dart';
import '../../ui/theme/tokens.dart';

bool _reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Pops [child] in (scale 0.8 → 1, fading in) over 280 ms after [order]
/// × 70 ms. Never blocks taps; no timers. Shown as is under reduce motion.
class ExplorePopIn extends StatelessWidget {
  const ExplorePopIn({required this.order, required this.child, super.key});

  final int order;
  final Widget child;

  static const _each = 280;
  static const _stagger = 70;

  @override
  Widget build(BuildContext context) {
    if (_reduceMotion(context)) return child;
    final delay = order * _stagger;
    final total = delay + _each;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      builder: (context, t, child) {
        final local = ((t * total - delay) / _each).clamp(0.0, 1.0);
        final e = Curves.easeOutBack.transform(local);
        return Opacity(
          opacity: local,
          child: Transform.scale(scale: 0.8 + 0.2 * e, child: child),
        );
      },
      child: child,
    );
  }
}

/// The right answer, big in the middle: picture, name, a tick and a burst
/// of stars. Never touched.
class ExploreReveal extends StatelessWidget {
  const ExploreReveal({
    required this.item,
    required this.subject,
    required this.size,
    super.key,
  });

  final GeoItem item;
  final Subject subject;
  final double size;

  @override
  Widget build(BuildContext context) {
    final reduce = _reduceMotion(context);
    final card = Container(
      width: size,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      decoration: raisedDecoration(
        accent: GameColors.correctRing,
        tint: subject.tint,
        radius: AppRadii.card,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            children: [
              SizedBox(
                width: size - 24,
                height: size - 24,
                child: Image.asset(
                  item.image,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
              const Positioned(
                right: 0,
                top: 0,
                child: Icon(Icons.check_circle_rounded,
                    color: GameColors.correctRing, size: 40),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            item.name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              color: subject.color,
            ),
          ),
        ],
      ),
    );
    final Widget shown = reduce
        ? card
        : TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutBack,
            builder: (context, t, child) => Transform.scale(
                scale: 0.6 + 0.4 * t,
                child: Opacity(opacity: t.clamp(0.0, 1.0), child: child)),
            child: card,
          );
    return IgnorePointer(
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          shown,
          if (!reduce)
            Positioned.fill(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 700),
                builder: (context, t, _) =>
                    CustomPaint(painter: _StarBurstPainter(t)),
              ),
            ),
        ],
      ),
    );
  }
}

class _StarBurstPainter extends CustomPainter {
  const _StarBurstPainter(this.t);

  final double t;

  static const _colors = [
    GameColors.fuelGold,
    AppColors.accent,
    GameColors.correctRing,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final c = size.center(Offset.zero);
    final reach =
        size.shortestSide * (0.35 + 0.4 * Curves.easeOut.transform(t));
    final fade = 1 - t;
    for (var i = 0; i < 6; i++) {
      final a = -math.pi / 2 + i * math.pi / 3;
      final p = c + Offset(math.cos(a), math.sin(a)) * reach;
      _star(canvas, p, 10 + 4 * (1 - t),
          Paint()..color = _colors[i % 3].withOpacity(fade));
    }
  }

  void _star(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path();
    for (var k = 0; k < 10; k++) {
      final rr = k.isEven ? r : r * 0.45;
      final a = -math.pi / 2 + k * math.pi / 5;
      final p = c + Offset(math.cos(a), math.sin(a)) * rr;
      k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path..close(), paint);
  }

  @override
  bool shouldRepaint(_StarBurstPainter old) => old.t != t;
}

/// The island picture, faint, filling empty space. Decoration only.
class ExploreScenery extends StatelessWidget {
  const ExploreScenery({required this.image, super.key});

  final String image;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ExcludeSemantics(
          child: Opacity(
            opacity: 0.35,
            child: Image.asset(image,
                fit: BoxFit.contain,
                alignment: Alignment.bottomCenter,
                excludeFromSemantics: true,
                errorBuilder: (_, __, ___) => const SizedBox.shrink()),
          ),
        ),
      );
}
