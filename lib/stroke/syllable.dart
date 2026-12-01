import 'dart:math' as math;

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
