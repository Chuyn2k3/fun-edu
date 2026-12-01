import 'dart:math' as math;

import 'dictation.dart';
import 'dictation_window.dart';
import 'geometry.dart';
import 'glyph.dart';

/// A syllable as glyph ids: its letters left to right and its tone mark.
class ParsedSyllable {
  const ParsedSyllable(this.letterIds, this.markId, this.markOn);

  final List<String> letterIds;

  /// `dau-sac|huyen|hoi|nga|nang`; null without a tone mark.
  final String? markId;

  /// Index of the letter carrying [markId].
  final int? markOn;
}

const _marks = ['dau-sac', 'dau-huyen', 'dau-hoi', 'dau-nga', 'dau-nang'];

/// Base vowel → its five toned forms, in [_marks] order.
const _toned = {
  'a': 'áàảãạ', 'ă': 'ắằẳẵặ', 'â': 'ấầẩẫậ', 'e': 'éèẻẽẹ', 'ê': 'ếềểễệ', //
  'i': 'íìỉĩị', 'o': 'óòỏõọ', 'ô': 'ốồổỗộ', 'ơ': 'ớờởỡợ', 'u': 'úùủũụ',
  'ư': 'ứừửữự', 'y': 'ýỳỷỹỵ',
};

const _letterIds = {
  'ă': 'chu-aw', 'â': 'chu-aa', 'đ': 'chu-dd', 'ê': 'chu-ee', //
  'ô': 'chu-oo', 'ơ': 'chu-ow', 'ư': 'chu-uw',
};

/// Splits [word] (lowercase, at most one tone mark) into glyph ids.
ParsedSyllable parseSyllable(String word) {
  final letters = <String>[];
  String? mark;
  int? on;
  for (final ch in word.split('')) {
    var base = ch;
    for (final e in _toned.entries) {
      final i = e.value.indexOf(ch);
      if (i >= 0) {
        base = e.key;
        mark = _marks[i];
        on = letters.length;
      }
    }
    letters.add(_letterIds[base] ?? 'chu-$base');
  }
  return ParsedSyllable(letters, mark, on);
}

/// The model of a syllable: letters placed left to right in the shared
/// 12-ô-li frame, the tone mark over (or under) its vowel.
class SyllableModel {
  const SyllableModel({
    required this.word,
    required this.spelling,
    required this.letters,
    required this.mark,
    required this.markOn,
    required this.paper,
  });

  final String word;
  final String spelling;
  final List<Glyph> letters;
  final Glyph? mark;
  final int? markOn;

  /// The writing paper (frame units, square) every syllable is written on.
  final GlyphRuling paper;
}

/// Gap between letters of a syllable, in ô li.
const syllableLetterGap = 0.6;

/// Minimum side of the syllable paper, in ô li.
const syllablePaperCells = 14.0;

({double x0, double x1, double y0, double y1}) _box(Iterable<Stroke> strokes) {
  var x0 = double.infinity, y0 = double.infinity;
  var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
  for (final s in strokes) {
    for (final p in s.points) {
      x0 = math.min(x0, p.x);
      x1 = math.max(x1, p.x);
      y0 = math.min(y0, p.y);
      y1 = math.max(y1, p.y);
    }
  }
  return (x0: x0, x1: x1, y0: y0, y1: y1);
}

Glyph _moved(Glyph g, double dx, double dy) {
  final r = g.ruling;
  return Glyph(
    id: g.id,
    label: g.label,
    speech: g.speech,
    context: g.context,
    ruling: r == null
        ? null
        : GlyphRuling(
            cell: r.cell,
            baseline: r.baseline,
            windowX: r.windowX + dx,
            windowY: r.windowY + dy,
            windowSide: r.windowSide,
          ),
    strokes: [
      for (final s in g.strokes)
        Stroke([for (final p in s.points) Point2(p.x + dx, p.y + dy)]),
    ],
  );
}

double _cell(Map<String, Glyph> glyphs) =>
    glyphs['chu-a']?.ruling?.cell ?? 1 / 12;

/// Letters and mark of [word] placed in the frame (paper not yet chosen).
(List<Glyph>, Glyph?, int?) _place(String word, Map<String, Glyph> glyphs) {
  final parsed = parseSyllable(word);
  final cell = _cell(glyphs);
  final src = [for (final id in parsed.letterIds) glyphs[id]!];
  final boxes = [for (final g in src) _box(g.strokes)];
  final total = boxes.fold<double>(0, (w, b) => w + b.x1 - b.x0) +
      syllableLetterGap * cell * (src.length - 1);
  var x = 0.5 - total / 2;
  final letters = <Glyph>[];
  for (var i = 0; i < src.length; i++) {
    letters.add(_moved(src[i], x - boxes[i].x0, 0));
    x += boxes[i].x1 - boxes[i].x0 + syllableLetterGap * cell;
  }
  Glyph? mark;
  final on = parsed.markOn;
  if (parsed.markId != null && on != null) {
    final m = glyphs[parsed.markId]!;
    final mb = _box(m.strokes);
    final ab = _box(glyphs['chu-a']!.strokes);
    final vb = _box(letters[on].strokes);
    final dx = (vb.x0 + vb.x1) / 2 - (mb.x0 + mb.x1) / 2;
    final below = parsed.markId == 'dau-nang';
    final dy = below
        ? (vb.y1 + (mb.y0 - ab.y1)) - mb.y0
        : (vb.y0 - (ab.y0 - mb.y1)) - mb.y1;
    mark = _moved(m, dx, dy);
  }
  return (letters, mark, on);
}

/// The square paper holding every syllable of [words]: at least
/// [syllablePaperCells] ô li, the widest syllable plus 2 ô li, centred on
/// the frame and on the band from the tallest top to the lowest bottom.
GlyphRuling syllablePaperFor(List<String> words, Map<String, Glyph> glyphs) {
  final cell = _cell(glyphs);
  var width = 0.0;
  var top = double.infinity, bottom = double.negativeInfinity;
  for (final w in words) {
    final (letters, mark, _) = _place(w, glyphs);
    final b = _box([
      for (final g in [...letters, if (mark != null) mark]) ...g.strokes,
    ]);
    width = math.max(width, b.x1 - b.x0);
    top = math.min(top, b.y0);
    bottom = math.max(bottom, b.y1);
  }
  final side = math.max(syllablePaperCells * cell, width + 2 * cell);
  final a = glyphs['chu-a']?.ruling;
  return GlyphRuling(
    cell: cell,
    baseline: a?.baseline ?? 2 / 3,
    windowX: 0.5 - side / 2,
    windowY: (top + bottom) / 2 - side / 2,
    windowSide: side,
  );
}

/// The model of [word]; [paper] defaults to a paper for this word alone.
SyllableModel buildSyllable(
  String word,
  String spelling,
  Map<String, Glyph> glyphs,
  GlyphRuling? paper,
) {
  final (letters, mark, on) = _place(word, glyphs);
  return SyllableModel(
    word: word,
    spelling: spelling,
    letters: letters,
    mark: mark,
    markOn: on,
    paper: paper ?? syllablePaperFor([word], glyphs),
  );
}

/// Strokes of [letter] before its trailing details (the dot of i, the bar
/// of t and đ, the hat of â ê ô, the breve of ă, the horn of ơ ư): trailing
/// strokes shorter than 2.5 ô li. The first stroke is always body.
int bodyStrokeCount(Glyph letter) {
  final cell = letter.ruling?.cell ?? 1 / 12;
  var n = letter.strokes.length;
  while (n > 1 && pathLength(letter.strokes[n - 1].points) < 2.5 * cell) {
    n--;
  }
  return n;
}

// --- Grading -----------------------------------------------------------

/// Why a dictated syllable was not accepted.
enum SyllableError {
  missingStrokes,
  extraStrokes,
  forgotMark,
  wrongLetter,
  misplacedMark,
  wrongMark,
}

/// A tone mark may be this much smaller / bigger than the model's (children
/// write marks big).
const markMinScale = 0.5;
const markMaxScale = 2.5;

/// The grade of a whole syllable.
class SyllableResult {
  const SyllableResult({
    required this.ok,
    this.error,
    this.letterIndex,
    this.inner,
    this.letterStrokes = const [],
    this.markStrokes = const [],
  });

  final bool ok;
  final SyllableError? error;

  /// The wrong letter ([SyllableError.wrongLetter]).
  final int? letterIndex;

  /// The wrong letter's or mark's grade.
  final DictationResult? inner;

  /// The child's strokes of each letter (paper window coordinates), in model
  /// order; empty when the strokes could not be split.
  final List<List<Stroke>> letterStrokes;
  final List<Stroke> markStrokes;
}

Point2 _centroid(Stroke s) {
  var x = 0.0, y = 0.0;
  for (final p in s.points) {
    x += p.x;
    y += p.y;
  }
  return Point2(x / s.points.length, y / s.points.length);
}

/// One way to read the child's strokes; null when it does not fit.
class _Reading {
  _Reading(this.letters, this.mark);

  final List<List<Stroke>> letters;
  final Stroke? mark;
}

/// Grades [drawn] (paper window coordinates) against [model]: tries every
/// reading of the strokes — each letter's details (dot, bar, hat, breve,
/// horn) right after its body or after all bodies, the tone mark last or
/// among those late strokes, or no mark at all — and keeps the best grade.
///
/// A tone mark on i may replace its dot (í, ỉ, as in print): the dotless i
/// is tried too.
SyllableResult gradeSyllable(SyllableModel model, List<Stroke> drawn) {
  final variants = [model.letters];
  final on = model.markOn;
  if (model.mark != null &&
      on != null &&
      model.letters[on].id == 'chu-i' &&
      model.letters[on].strokes.length > 1) {
    final i = model.letters[on];
    variants.add([
      for (var k = 0; k < model.letters.length; k++)
        k == on
            ? Glyph(
                id: i.id,
                label: i.label,
                speech: i.speech,
                ruling: i.ruling,
                strokes: [i.strokes.first],
              )
            : model.letters[k],
    ]);
  }
  SyllableResult? best;
  var bestRank = -1;
  for (final letters in variants) {
    final r = _gradeWith(model, letters, drawn);
    if (r == null) continue;
    final rank = _rank(r, model);
    if (rank > bestRank) {
      bestRank = rank;
      best = r;
    }
  }
  if (best != null) return best;
  final named = _nameOddDetail(model, drawn);
  if (named != null) return named;
  final total = model.letters.fold<int>(0, (a, g) => a + g.strokes.length) +
      (model.mark != null ? 1 : 0);
  return SyllableResult(
    ok: false,
    error: drawn.length < total
        ? SyllableError.missingStrokes
        : SyllableError.extraStrokes,
  );
}

/// One stroke too few or too many, caused by one letter's detail (a hat,
/// dot, horn or breve left out, or one added — ô for o, ơ for o, a tone
/// mark on a word without one): names that letter as wrong, so Chíp can
/// show it. Null when no single detail explains the count.
SyllableResult? _nameOddDetail(SyllableModel model, List<Stroke> drawn) {
  final letters = model.letters;
  final total = letters.fold<int>(0, (a, g) => a + g.strokes.length) +
      (model.mark != null ? 1 : 0);
  if (drawn.length == total - 1) {
    for (var i = 0; i < letters.length; i++) {
      final g = letters[i];
      if (g.strokes.length <= bodyStrokeCount(g)) continue;
      final without = [
        for (var k = 0; k < letters.length; k++)
          k == i
              ? Glyph(
                  id: g.id,
                  label: g.label,
                  speech: g.speech,
                  ruling: g.ruling,
                  strokes: g.strokes.sublist(0, g.strokes.length - 1),
                )
              : letters[k],
      ];
      final r = _gradeWith(model, without, drawn);
      if (r != null && r.ok) {
        return SyllableResult(
          ok: false,
          error: SyllableError.wrongLetter,
          letterIndex: i,
          letterStrokes: r.letterStrokes,
          markStrokes: r.markStrokes,
        );
      }
    }
  }
  if (drawn.length == total + 1) {
    for (var j = 0; j < drawn.length; j++) {
      final rest = [...drawn.sublist(0, j), ...drawn.sublist(j + 1)];
      final r = _gradeWith(model, letters, rest);
      if (r == null || !r.ok) continue;
      final c = _centroid(drawn[j]).x;
      var at = 0;
      var best = double.infinity;
      for (var i = 0; i < r.letterStrokes.length; i++) {
        final b = _box(r.letterStrokes[i]);
        final d = c < b.x0
            ? b.x0 - c
            : c > b.x1
                ? c - b.x1
                : 0.0;
        if (d < best) {
          best = d;
          at = i;
        }
      }
      return SyllableResult(
        ok: false,
        error: SyllableError.wrongLetter,
        letterIndex: at,
        letterStrokes: r.letterStrokes,
        markStrokes: r.markStrokes,
      );
    }
  }
  return null;
}

/// The best grade of [drawn] read against [letters] (the model's letters,
/// or a variant of them); null when no reading fits the stroke count.
SyllableResult? _gradeWith(
  SyllableModel model,
  List<Glyph> letters,
  List<Stroke> drawn,
) {
  final paper = model.paper;
  final n = letters.length;
  final counts = [for (final g in letters) g.strokes.length];
  final bodies = [for (final g in letters) bodyStrokeCount(g)];
  final total = counts.fold<int>(0, (a, b) => a + b);
  final hasMark = model.mark != null;
  final withDetails = [
    for (var i = 0; i < n; i++)
      if (counts[i] > bodies[i]) i,
  ];

  final readings = <_Reading>[];
  for (var mask = 0; mask < (1 << withDetails.length); mask++) {
    final deferred = {
      for (var j = 0; j < withDetails.length; j++)
        if (mask & (1 << j) != 0) withDetails[j],
    };
    for (final mark in hasMark ? [true, false] : [false]) {
      if (total + (mark ? 1 : 0) != drawn.length) continue;
      final parts = <List<Stroke>>[];
      var at = 0;
      for (var i = 0; i < n; i++) {
        final take = deferred.contains(i) ? bodies[i] : counts[i];
        parts.add(drawn.sublist(at, at + take));
        at += take;
      }
      final tail = drawn.sublist(at);
      final markChoices = mark ? List.generate(tail.length, (i) => i) : [-1];
      for (final mi in markChoices) {
        final rest = [
          for (var j = 0; j < tail.length; j++)
            if (j != mi) tail[j],
        ];
        final got = {for (final i in deferred) i: <Stroke>[]};
        for (final s in rest) {
          final c = _centroid(s).x;
          int? best;
          var bestD = double.infinity;
          for (final i in deferred) {
            final b = _box(parts[i]);
            final d = c < b.x0
                ? b.x0 - c
                : c > b.x1
                    ? c - b.x1
                    : 0.0;
            if (d < bestD) {
              bestD = d;
              best = i;
            }
          }
          got[best]!.add(s);
        }
        if (deferred.any((i) => got[i]!.length != counts[i] - bodies[i])) {
          continue;
        }
        readings.add(_Reading(
          [
            for (var i = 0; i < n; i++)
              deferred.contains(i) ? [...parts[i], ...got[i]!] : parts[i],
          ],
          mi >= 0 ? tail[mi] : null,
        ));
      }
    }
  }

  if (readings.isEmpty) return null;

  SyllableResult? best;
  var bestRank = -1;
  for (final r in readings) {
    final graded = _grade(model, letters, paper, r);
    final rank = _rank(graded, model);
    if (rank > bestRank) {
      bestRank = rank;
      best = graded;
    }
  }
  return best!;
}

int _rank(SyllableResult r, SyllableModel m) {
  if (r.ok) return 1 << 20;
  final prefix = r.letterIndex ?? m.letters.length;
  return prefix * 10 +
      switch (r.error) {
        SyllableError.wrongMark || SyllableError.misplacedMark => 3,
        SyllableError.forgotMark => 2,
        _ => 0,
      };
}

SyllableResult _grade(
  SyllableModel model,
  List<Glyph> letters,
  GlyphRuling paper,
  _Reading r,
) {
  for (var i = 0; i < letters.length; i++) {
    final g = letters[i];
    final result = gradeDictation(
      glyphInGroup(g, paper),
      r.letters[i],
      dictationConfig(g, paper),
      barConfig: dictationConfig(g, paper, bar: true),
      isBar: isShortBar,
    );
    if (!result.ok) {
      return SyllableResult(
        ok: false,
        error: SyllableError.wrongLetter,
        letterIndex: i,
        inner: result,
        letterStrokes: r.letters,
        markStrokes: [if (r.mark != null) r.mark!],
      );
    }
  }
  final mark = model.mark;
  final on = model.markOn;
  if (mark == null || on == null) {
    return SyllableResult(ok: true, letterStrokes: r.letters);
  }
  final drawnMark = r.mark;
  if (drawnMark == null) {
    return SyllableResult(
        ok: false, error: SyllableError.forgotMark, letterStrokes: r.letters);
  }
  final cell = paper.cell / paper.windowSide;
  List<Stroke> body(int i) =>
      r.letters[i].take(bodyStrokeCount(letters[i])).toList();
  final vb = _box(body(on));
  final c = _centroid(drawnMark);
  // Horizontal distance from the mark to letter [i]'s body (0 inside it).
  double gap(int i) {
    final b = _box(body(i));
    return c.x < b.x0
        ? b.x0 - c.x
        : c.x > b.x1
            ? c.x - b.x1
            : 0.0;
  }

  // A mark nearer another letter (the i of "đồi") is not on this vowel.
  final nearest = [
    for (var i = 0; i < letters.length; i++)
      if (i != on) gap(i),
  ].every((g) => gap(on) <= g);
  final below = mark.id == 'dau-nang';
  final placed = nearest &&
      c.x >= vb.x0 - 0.5 * cell &&
      c.x <= vb.x1 + 1.5 * cell &&
      (below ? c.y > vb.y1 : c.y < vb.y0);
  if (!placed) {
    return SyllableResult(
      ok: false,
      error: SyllableError.misplacedMark,
      letterStrokes: r.letters,
      markStrokes: [drawnMark],
    );
  }
  final shape = gradeDictation(
    glyphInGroup(mark, paper),
    [drawnMark],
    dictationConfig(mark, paper),
    minScale: markMinScale,
    maxScale: markMaxScale,
  );
  if (!shape.ok) {
    return SyllableResult(
      ok: false,
      error: SyllableError.wrongMark,
      inner: shape,
      letterStrokes: r.letters,
      markStrokes: [drawnMark],
    );
  }
  return SyllableResult(
      ok: true, letterStrokes: r.letters, markStrokes: [drawnMark]);
}
