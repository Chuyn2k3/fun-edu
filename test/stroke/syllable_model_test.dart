import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/stroke/dictation_window.dart';
import 'package:funedu/stroke/glyph.dart';
import 'package:funedu/stroke/syllable.dart';
import 'package:funedu/vietnamese/vietnamese_generator.dart';

Glyph _load(String id) => Glyph.fromJson(
      jsonDecode(File('assets/glyphs/$id.json').readAsStringSync())
          as Map<String, dynamic>,
    );

final _glyphs = {
  for (final f in Directory('assets/glyphs').listSync())
    if (f.path.endsWith('.json'))
      f.uri.pathSegments.last.replaceAll('.json', ''):
          _load(f.uri.pathSegments.last.replaceAll('.json', '')),
};

({double x0, double x1, double y0, double y1}) _box(Glyph g) {
  var x0 = double.infinity, y0 = double.infinity;
  var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
  for (final s in g.strokes) {
    for (final p in s.points) {
      x0 = math.min(x0, p.x);
      x1 = math.max(x1, p.x);
      y0 = math.min(y0, p.y);
      y1 = math.max(y1, p.y);
    }
  }
  return (x0: x0, x1: x1, y0: y0, y1: y1);
}

void main() {
  test('parseSyllable splits letters and the tone mark', () {
    void check(String w, List<String> letters, String? mark, int? on) {
      final p = parseSyllable(w);
      expect(p.letterIds, letters, reason: w);
      expect(p.markId, mark, reason: w);
      expect(p.markOn, on, reason: w);
    }

    check('cá', ['chu-c', 'chu-a'], 'dau-sac', 1);
    check('trời', ['chu-t', 'chu-r', 'chu-ow', 'chu-i'], 'dau-huyen', 2);
    check('quả', ['chu-q', 'chu-u', 'chu-a'], 'dau-hoi', 2);
    check('khăn', ['chu-k', 'chu-h', 'chu-aw', 'chu-n'], null, null);
    check('đồi', ['chu-dd', 'chu-oo', 'chu-i'], 'dau-huyen', 1);
    check('ghế', ['chu-g', 'chu-h', 'chu-ee'], 'dau-sac', 2);
    check('mũ', ['chu-m', 'chu-u'], 'dau-nga', 1);
  });

  test('every dictation syllable parses to existing glyphs', () {
    expect(dictationSyllables, hasLength(40));
    for (final (word, _) in dictationSyllables) {
      final p = parseSyllable(word);
      for (final id in [...p.letterIds, if (p.markId != null) p.markId!]) {
        expect(_glyphs.containsKey(id), isTrue, reason: '$word: $id');
      }
    }
  });

  test('bodyStrokeCount leaves out dots, bars, hats, breves and horns', () {
    const expected = {
      'chu-a': 2, 'chu-aa': 2, 'chu-aw': 2, 'chu-dd': 2, 'chu-t': 1, //
      'chu-i': 1, 'chu-oo': 1, 'chu-ow': 1, 'chu-uw': 1, 'chu-ee': 1,
      'chu-e': 1, 'chu-c': 1, 'chu-x': 2, 'chu-q': 2, 'chu-g': 2,
    };
    expected.forEach((id, n) {
      expect(bodyStrokeCount(_glyphs[id]!), n, reason: id);
    });
  });

  test('letters go left to right with a 0.6 ô li gap', () {
    final m = buildSyllable('trời', 'x', _glyphs, null);
    for (var i = 0; i + 1 < m.letters.length; i++) {
      final a = _box(m.letters[i]), b = _box(m.letters[i + 1]);
      expect(b.x0 - a.x1, closeTo(0.6 / 12, 1e-5));
    }
  });

  test('the mark sits over its vowel', () {
    for (final w in ['cá', 'trời', 'đồi', 'gà']) {
      final m = buildSyllable(w, 'x', _glyphs, null);
      final v = _box(m.letters[m.markOn!]), d = _box(m.mark!);
      expect((d.x0 + d.x1) / 2, closeTo((v.x0 + v.x1) / 2, 1e-9), reason: w);
      expect(d.y1, lessThan(v.y0), reason: w);
    }
  });

  test('one paper holds every syllable', () {
    final words = [for (final (w, _) in dictationSyllables) w];
    final paper = syllablePaperFor(words, _glyphs);
    expect(paper.windowSide, greaterThanOrEqualTo(14 / 12 - 1e-9));
    for (final w in words) {
      final m = buildSyllable(w, 'x', _glyphs, paper);
      for (final g in [...m.letters, if (m.mark != null) m.mark!]) {
        for (final s in glyphInGroup(g, paper).strokes) {
          for (final p in s.points) {
            expect(p.x, inInclusiveRange(0, 1), reason: w);
            expect(p.y, inInclusiveRange(0, 1), reason: w);
          }
        }
      }
    }
  });
}
