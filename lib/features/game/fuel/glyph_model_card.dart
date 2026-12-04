import 'package:flutter/material.dart';

import '../../../stroke/geometry.dart';
import '../../../stroke/glyph.dart';
import '../../../ui/theme/tokens.dart';
import '../../writing/ruled_paper.dart';

/// The glyph to copy in "Nạp nhiên liệu": [model] (window coordinates) on ô
/// li, each stroke numbered at its start. Look only: never touched, never
/// graded.
class GlyphModelCard extends StatelessWidget {
  const GlyphModelCard({required this.model, required this.size, super.key});

  final Glyph model;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Semantics(
        label: 'Mẫu ${model.label}',
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: AppColors.card.withOpacity(0.92),
            borderRadius: BorderRadius.circular(AppRadii.tile),
            border: Border.all(color: AppColors.primary, width: 2),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.tile - 2),
            child: Stack(
              children: [
                Positioned.fill(
                    child: RuledPaper(ruling: model.ruling, grid: true)),
                Positioned.fill(
                  child: CustomPaint(painter: _ModelPainter(model.strokes)),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.only(
                          bottomRight: Radius.circular(AppRadii.tile)),
                    ),
                    child: const Text(
                      'Mẫu',
                      style: TextStyle(
                        color: AppColors.card,
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModelPainter extends CustomPainter {
  const _ModelPainter(this.strokes);

  final List<Stroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final ink = Paint()
      ..color = AppColors.text
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = side * 0.045;
    Offset at(Point2 p) => Offset(p.x * side, p.y * side);
    for (final s in strokes) {
      if (s.points.isEmpty) continue;
      if (s.points.length == 1) {
        canvas.drawCircle(
            at(s.points.first), side * 0.03, Paint()..color = AppColors.text);
        continue;
      }
      final path = Path()..moveTo(at(s.points.first).dx, at(s.points.first).dy);
      for (final p in s.points.skip(1)) {
        path.lineTo(at(p).dx, at(p).dy);
      }
      canvas.drawPath(path, ink);
    }
    // Stroke numbers last, on top of the ink.
    final r = side * 0.075;
    for (var i = 0; i < strokes.length; i++) {
      if (strokes[i].points.isEmpty) continue;
      final c = at(strokes[i].points.first);
      canvas.drawCircle(c, r, Paint()..color = AppColors.primary);
      final tp = TextPainter(
        text: TextSpan(
          text: '${i + 1}',
          style: TextStyle(
            color: AppColors.card,
            fontSize: r * 1.3,
            fontWeight: FontWeight.w900,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_ModelPainter old) => !identical(old.strokes, strokes);
}
