import 'dart:math' as math;

import 'geometry.dart';
import 'glyph.dart';

/// The ô li a dictated glyph is written on. One paper per group, so the
/// paper never gives the answer away (a tall letter would get a taller
/// window); Chíp already says the group ("số…", "chữ…", "chữ … hoa").
enum DictationGroup { digit, lower, capital }

/// The dictation group of [glyphId]; null for glyphs not asked in
/// dictation (basic strokes, tone marks).
DictationGroup? dictationGroupOf(String glyphId) {
  if (glyphId.startsWith('so-')) return DictationGroup.digit;
  if (glyphId.startsWith('chu-')) return DictationGroup.lower;
  if (glyphId.startsWith('hoa-')) return DictationGroup.capital;
  return null;
}

/// One square window (frame units) holding every member's window, centred
/// on their union; cell and baseline of the first member. Null when no
/// member has a ruling (digits use the pad as is).
GlyphRuling? groupRuling(Iterable<Glyph> members) {
  final rulings = [
    for (final m in members)
      if (m.ruling != null) m.ruling!,
  ];
  if (rulings.isEmpty) return null;
  var x0 = double.infinity, y0 = double.infinity;
  var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
  for (final r in rulings) {
    x0 = math.min(x0, r.windowX);
    y0 = math.min(y0, r.windowY);
    x1 = math.max(x1, r.windowX + r.windowSide);
    y1 = math.max(y1, r.windowY + r.windowSide);
  }
  final side = math.max(x1 - x0, y1 - y0);
  return GlyphRuling(
    cell: rulings.first.cell,
    baseline: rulings.first.baseline,
    windowX: (x0 + x1 - side) / 2,
    windowY: (y0 + y1 - side) / 2,
    windowSide: side,
  );
}

/// [g] in the window coordinates of [group] (0..1 over the group window);
/// [g] in its own window when [group] is null.
Glyph glyphInGroup(Glyph g, GlyphRuling? group) {
  if (group == null || g.ruling == null) return g.inWindow();
  return Glyph(
    id: g.id,
    label: g.label,
    speech: g.speech,
    context: g.context,
    ruling: group,
    strokes: g.strokes,
  ).inWindow();
}

/// A stroke in [group] window coordinates moved into [g]'s own window
/// (`g.inWindow()`), where tracing logs its strokes.
Stroke groupToGlyphWindow(Stroke s, Glyph g, GlyphRuling? group) {
  final r = g.ruling;
  if (group == null || r == null) return s;
  return Stroke([
    for (final p in s.points)
      Point2(
        (group.windowX + p.x * group.windowSide - r.windowX) / r.windowSide,
        (group.windowY + p.y * group.windowSide - r.windowY) / r.windowSide,
      ),
  ]);
}
