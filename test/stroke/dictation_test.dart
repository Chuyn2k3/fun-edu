import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/stroke/dictation.dart';
import 'package:funedu/stroke/geometry.dart';
import 'package:funedu/stroke/glyph.dart';
import 'package:funedu/stroke/grader.dart';

Glyph _load(String id) => Glyph.fromJson(
      jsonDecode(File('assets/glyphs/$id.json').readAsStringSync())
          as Map<String, dynamic>,
    ).inWindow();

DictationResult _grade(Glyph model, List<Stroke> drawn) =>
    gradeDictation(model, drawn, const GradeConfig().forGlyph(model));

/// [strokes] scaled by [k] around (0.5, 0.5), then moved by (dx, dy).
List<Stroke> _move(List<Stroke> strokes,
        {double k = 1, double dx = 0, double dy = 0}) =>
    [
      for (final s in strokes)
        Stroke([
          for (final p in s.points)
            Point2((p.x - 0.5) * k + 0.5 + dx, (p.y - 0.5) * k + 0.5 + dy),
        ]),
    ];

void main() {
  for (final id in ['so-1', 'chu-a', 'chu-b', 'hoa-a']) {
    test('$id: the model strokes as drawn are ok', () {
      final g = _load(id);
      final r = _grade(g, g.strokes);
      expect(r.ok, isTrue, reason: '${r.error} at ${r.firstWrong}');
      expect(r.perStroke, hasLength(g.strokes.length));
      expect(r.firstWrong, isNull);
    });
  }

  for (final k in [0.8, 1.3]) {
    test('chu-b shifted and scaled ${k}x is ok', () {
      final g = _load('chu-b');
      final r = _grade(g, _move(g.strokes, k: k, dx: 0.1, dy: -0.05));
      expect(r.ok, isTrue, reason: '${r.error} at ${r.firstWrong}');
    });
  }

  for (final k in [0.5, 1.8]) {
    test('chu-b scaled ${k}x is wrongSize', () {
      final g = _load('chu-b');
      final r = _grade(g, _move(g.strokes, k: k));
      expect(r.ok, isFalse);
      expect(r.error, DictationError.wrongSize);
    });
  }

  test('chu-a with two strokes swapped is wrongOrder', () {
    final g = _load('chu-a');
    expect(g.strokes.length, greaterThanOrEqualTo(2));
    final drawn = [g.strokes[1], g.strokes[0], ...g.strokes.skip(2)];
    final r = _grade(g, drawn);
    expect(r.error, DictationError.wrongOrder);
    expect(r.firstWrong, 0);
  });

  test('chu-b with the last stroke reversed is wrongDirection', () {
    final g = _load('chu-b');
    final last = g.strokes.length - 1;
    final drawn = [
      ...g.strokes.take(last),
      Stroke(g.strokes[last].points.reversed.toList()),
    ];
    final r = _grade(g, drawn);
    expect(r.error, DictationError.wrongDirection);
    expect(r.firstWrong, last);
  });

  test('a missing last stroke is missingStroke', () {
    final g = _load('chu-a');
    final r = _grade(g, g.strokes.take(g.strokes.length - 1).toList());
    expect(r.error, DictationError.missingStroke);
    expect(r.firstWrong, g.strokes.length - 1);
    expect(r.perStroke, isEmpty);
  });

  test('an extra stroke is extraStroke', () {
    final g = _load('so-1');
    final r = _grade(g, [...g.strokes, g.strokes.last]);
    expect(r.error, DictationError.extraStroke);
    expect(r.ok, isFalse);
  });

  test('an o written when asked for c is not ok', () {
    final c = _load('chu-c');
    final o = _load('chu-o');
    expect(_grade(c, o.strokes).ok, isFalse);
  });

  test('a single tiny dot does not throw', () {
    final g = _load('so-1');
    const dot = Stroke([Point2(0.4, 0.4), Point2(0.4, 0.4)]);
    final r = _grade(g, List.filled(g.strokes.length, dot));
    expect(r.ok, isFalse);
  });

  test('aligned strokes sit on the model when ok', () {
    final g = _load('chu-b');
    final r = _grade(g, _move(g.strokes, k: 1.2, dx: -0.08));
    expect(r.ok, isTrue);
    expect(r.aligned, hasLength(g.strokes.length));
    for (var i = 0; i < g.strokes.length; i++) {
      final a = r.aligned[i].points.first, m = g.strokes[i].points.first;
      expect((a.x - m.x).abs(), lessThan(1e-6));
      expect((a.y - m.y).abs(), lessThan(1e-6));
    }
  });

  test('the dot of i must be a dot, not a long stroke', () {
    final g = _load('chu-i');
    final dot = g.strokes.last.points.first;
    final long = Stroke([
      for (var k = 0; k <= 10; k++) Point2(dot.x - 0.15 + 0.03 * k, dot.y),
    ]);
    expect(_grade(g, [g.strokes.first, long]).ok, isFalse);
  });

  test('a small tap or short dash is still a dot', () {
    final g = _load('chu-i');
    final dot = g.strokes.last.points.first;
    final dash = Stroke([dot, Point2(dot.x + 0.02, dot.y + 0.01)]);
    expect(_grade(g, [g.strokes.first, dash]).ok, isTrue);
  });
}
