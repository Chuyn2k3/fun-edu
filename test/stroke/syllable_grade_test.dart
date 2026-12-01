import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/stroke/dictation_window.dart';
import 'package:funedu/stroke/geometry.dart';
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

final _paper =
    syllablePaperFor([for (final (w, _) in dictationSyllables) w], _glyphs);
final _cell = _paper.cell / _paper.windowSide;

SyllableModel _model(String w) => buildSyllable(w, w, _glyphs, _paper);

List<Stroke> _on(Glyph g) => glyphInGroup(g, _paper).strokes;

List<Stroke> _letter(SyllableModel m, int i) => _on(m.letters[i]);
List<Stroke> _mark(SyllableModel m) => _on(m.mark!);

/// The syllable written as the model: letters in order, then the mark.
List<Stroke> _asModel(SyllableModel m) => [
      for (var i = 0; i < m.letters.length; i++) ..._letter(m, i),
      if (m.mark != null) ..._mark(m),
    ];

Point2 _centre(List<Stroke> strokes) {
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
  return Point2((x0 + x1) / 2, (y0 + y1) / 2);
}

List<Stroke> _move(List<Stroke> strokes, Point2 about,
        {double k = 1, double dx = 0, double dy = 0}) =>
    [
      for (final s in strokes)
        Stroke([
          for (final p in s.points)
            Point2((p.x - about.x) * k + about.x + dx,
                (p.y - about.y) * k + about.y + dy),
        ]),
    ];

void main() {
  test('every syllable written as the model is ok', () {
    for (final (w, _) in dictationSyllables) {
      final m = _model(w);
      final r = gradeSyllable(m, _asModel(m));
      expect(r.ok, isTrue, reason: '$w: ${r.error} at ${r.letterIndex}');
    }
  });

  test('each letter moved ±1 ô li and scaled 0.85–1.2 is ok', () {
    final rng = math.Random(3);
    for (final w in ['trời', 'bóng', 'khăn', 'cá']) {
      final m = _model(w);
      for (var t = 0; t < 10; t++) {
        final drawn = <Stroke>[];
        List<Stroke>? markMoved;
        for (var i = 0; i < m.letters.length; i++) {
          final s = _letter(m, i);
          final c = _centre(s);
          final k = 0.85 + rng.nextDouble() * 0.35;
          final dx = (rng.nextDouble() * 2 - 1) * _cell;
          final dy = (rng.nextDouble() * 2 - 1) * _cell;
          drawn.addAll(_move(s, c, k: k, dx: dx, dy: dy));
          if (i == m.markOn) {
            markMoved = _move(_mark(m), c, k: k, dx: dx, dy: dy);
          }
        }
        if (markMoved != null) drawn.addAll(markMoved);
        final r = gradeSyllable(m, drawn);
        expect(r.ok, isTrue, reason: '$w #$t: ${r.error} at ${r.letterIndex}');
      }
    }
  });

  test('details written after all letter bodies are ok', () {
    List<Stroke> deferred(SyllableModel m, List<int> detailOrder,
        {bool markFirst = false}) {
      final bodies = <Stroke>[], details = <List<Stroke>>[];
      for (var i = 0; i < m.letters.length; i++) {
        final s = _letter(m, i);
        final b = bodyStrokeCount(m.letters[i]);
        bodies.addAll(s.take(b));
        details.add(s.skip(b).toList());
      }
      return [
        ...bodies,
        if (markFirst && m.mark != null) ..._mark(m),
        for (final i in detailOrder) ...details[i],
        if (!markFirst && m.mark != null) ..._mark(m),
      ];
    }

    final chim = _model('chim');
    expect(gradeSyllable(chim, deferred(chim, [2])).ok, isTrue);
    final tom = _model('tôm');
    expect(gradeSyllable(tom, deferred(tom, [0, 1])).ok, isTrue);
    final doi = _model('đồi');
    final r = gradeSyllable(doi, deferred(doi, [1, 0, 2], markFirst: true));
    expect(r.ok, isTrue, reason: '${r.error} at ${r.letterIndex}');
  });

  test('a tone mark 1 ô li higher over ô is ok', () {
    final m = _model('đồi');
    final drawn = [
      for (var i = 0; i < m.letters.length; i++) ..._letter(m, i),
      ..._move(_mark(m), const Point2(0, 0), dy: -_cell),
    ];
    expect(gradeSyllable(m, drawn).ok, isTrue);
  });

  test('a tone mark right of the hat is ok', () {
    final m = _model('ghế');
    final hat = _letter(m, 2).last;
    final markC = _centre(_mark(m)), hatC = _centre([hat]);
    final drawn = [
      for (var i = 0; i < m.letters.length; i++) ..._letter(m, i),
      ..._move(_mark(m), markC,
          dx: hatC.x + _cell - markC.x, dy: hatC.y - markC.y),
    ];
    final r = gradeSyllable(m, drawn);
    expect(r.ok, isTrue, reason: '${r.error}');
  });

  test('sắc for huyền and hỏi for ngã are wrongMark', () {
    for (final (asked, written) in [('gà', 'gá'), ('mũ', 'mủ')]) {
      final r = gradeSyllable(_model(asked), _asModel(_model(written)));
      expect(r.error, SyllableError.wrongMark, reason: asked);
    }
  });

  test('a mark over the consonant is misplacedMark', () {
    final m = _model('cá');
    final c = _centre(_letter(m, 0)), a = _centre(_letter(m, 1));
    final drawn = [
      ..._letter(m, 0),
      ..._letter(m, 1),
      ..._move(_mark(m), const Point2(0, 0), dx: c.x - a.x),
    ];
    expect(gradeSyllable(m, drawn).error, SyllableError.misplacedMark);
  });

  test('no mark is forgotMark', () {
    final m = _model('cá');
    final r = gradeSyllable(m, [..._letter(m, 0), ..._letter(m, 1)]);
    expect(r.error, SyllableError.forgotMark);
  });

  test('có for cá is wrongLetter at 1, not forgotMark', () {
    final r = gradeSyllable(_model('cá'), _asModel(_model('có')));
    expect(r.error, SyllableError.wrongLetter);
    expect(r.letterIndex, 1);
  });

  test('one stroke is missingStrokes; two more are extraStrokes', () {
    final m = _model('cá');
    expect(gradeSyllable(m, _letter(m, 0)).error, SyllableError.missingStrokes);
    final c = _letter(m, 0).first;
    expect(gradeSyllable(m, [..._asModel(m), c, c]).error,
        SyllableError.extraStrokes);
  });

  test('one stray copy of a letter stroke names that letter', () {
    final m = _model('cá');
    final r = gradeSyllable(m, [..._asModel(m), _letter(m, 0).first]);
    expect(r.error, SyllableError.wrongLetter);
    expect(r.letterIndex, 0);
  });

  test('a mark over the neighbouring i is misplacedMark', () {
    for (final w in ['đồi', 'núi']) {
      final m = _model(w);
      final i = m.letters.length - 1;
      final mark = _mark(m);
      final mc = _centre(mark), ic = _centre(_letter(m, i));
      final drawn = [
        for (var k = 0; k < m.letters.length; k++) ..._letter(m, k),
        ..._move(mark, mc, dx: ic.x - mc.x),
      ];
      expect(gradeSyllable(m, drawn).error, SyllableError.misplacedMark,
          reason: w);
    }
  });

  test('khỉ written without the dot of i is ok', () {
    final m = _model('khỉ');
    final drawn = [
      ..._letter(m, 0),
      ..._letter(m, 1),
      _letter(m, 2).first,
      ..._mark(m),
    ];
    final r = gradeSyllable(m, drawn);
    expect(r.ok, isTrue, reason: '${r.error} at ${r.letterIndex}');
  });

  test('a forgotten hat or dot names its letter', () {
    for (final (w, i) in [('tôm', 1), ('chim', 2), ('sơn', 1)]) {
      final m = _model(w);
      final drawn = [
        for (var k = 0; k < m.letters.length; k++)
          ...(k == i ? _letter(m, k).take(1) : _letter(m, k)),
        if (m.mark != null) ..._mark(m),
      ];
      final r = gradeSyllable(m, drawn);
      expect(r.error, SyllableError.wrongLetter, reason: w);
      expect(r.letterIndex, i, reason: w);
    }
  });

  test('an extra hat or mark names the letter it sits on', () {
    for (final (asked, written, i) in [
      ('con', 'cơn', 1),
      ('ba', 'bá', 1),
      ('tre', 'trẻ', 2),
    ]) {
      final r = gradeSyllable(_model(asked), _asModel(_model(written)));
      expect(r.error, SyllableError.wrongLetter, reason: asked);
      expect(r.letterIndex, i, reason: asked);
    }
  });
}
