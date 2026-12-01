import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/learning/writing_ladder.dart';
import 'package:funedu/stroke/dictation.dart';
import 'package:funedu/stroke/dictation_window.dart';
import 'package:funedu/stroke/geometry.dart';
import 'package:funedu/stroke/glyph.dart';
import 'package:funedu/stroke/grader.dart';

Glyph _load(String id) => Glyph.fromJson(
      jsonDecode(File('assets/glyphs/$id.json').readAsStringSync())
          as Map<String, dynamic>,
    );

List<Glyph> _ladder(String prefix) => [
      for (final id in writingLadder)
        if (id.startsWith(prefix)) _load(id),
    ];

double _height(Glyph g) {
  var lo = double.infinity, hi = double.negativeInfinity;
  for (final s in g.strokes) {
    for (final p in s.points) {
      lo = math.min(lo, p.y);
      hi = math.max(hi, p.y);
    }
  }
  return hi - lo;
}

void main() {
  final lower = _ladder('chu-');
  final capital = _ladder('hoa-');
  final lowerPaper = groupRuling(lower);
  final capitalPaper = groupRuling(capital);

  test('relative to the letter: as tracing; short bars x1.25', () {
    for (final g in [...lower, ...capital]) {
      final paper = g.id.startsWith('chu-') ? lowerPaper : capitalPaper;
      final own = g.inWindow();
      final tracing = const GradeConfig().forGlyph(own);
      final onPaper = glyphInGroup(g, paper);
      final dictation = dictationConfig(g, paper);
      final bar = dictationConfig(g, paper, bar: true);
      expect(dictation.tolerance / _height(onPaper),
          closeTo(tracing.tolerance / _height(own), 1e-9),
          reason: g.id);
      expect(bar.tolerance / _height(onPaper),
          closeTo(1.25 * tracing.tolerance / _height(own), 1e-9),
          reason: g.id);
      expect(
          bar.endpointTolerance! / _height(onPaper),
          closeTo(
              1.25 *
                  (tracing.endpointTolerance ?? tracing.tolerance) /
                  _height(own),
              1e-9),
          reason: g.id);
    }
  });

  test('the hats of â and ă are not short bars; the bar of A is', () {
    for (final id in ['hoa-a', 'chu-dd', 'chu-t']) {
      final g = glyphInGroup(
          _load(id), id.startsWith('chu-') ? lowerPaper : capitalPaper);
      final c = dictationConfig(
          _load(id), id.startsWith('chu-') ? lowerPaper : capitalPaper);
      expect(g.strokes.any((s) => isShortBar(s, c)), isTrue, reason: id);
    }
    for (final id in ['hoa-aa', 'hoa-aw', 'chu-aa', 'chu-aw']) {
      final g = _load(id);
      final paper = id.startsWith('chu-') ? lowerPaper : capitalPaper;
      final c = dictationConfig(g, paper);
      final last = glyphInGroup(g, paper).strokes.last;
      expect(isShortBar(last, c), isFalse, reason: id);
    }
  });

  test('hoa-a with its crossbar 15% of the letter higher is accepted', () {
    final g = _load('hoa-a');
    final model = glyphInGroup(g, capitalPaper);
    final h = _height(model);
    expect(model.strokes.length, greaterThanOrEqualTo(2));
    final drawn = [
      for (var i = 0; i < model.strokes.length; i++)
        i == 1
            ? Stroke([
                for (final p in model.strokes[i].points)
                  Point2(p.x, p.y - 0.15 * h),
              ])
            : model.strokes[i],
    ];
    final r = gradeDictation(model, drawn, dictationConfig(g, capitalPaper),
        barConfig: dictationConfig(g, capitalPaper, bar: true),
        isBar: isShortBar);
    expect(r.ok, isTrue, reason: '${r.error} at ${r.firstWrong}');
  });

  for (final (name, group, paper) in [
    ('lowercase', lower, lowerPaper),
    ('capitals', capital, capitalPaper),
  ]) {
    test('$name: another letter is never accepted on the group paper', () {
      final accepted = <String>[];
      for (final asked in group) {
        final model = glyphInGroup(asked, paper);
        final config = dictationConfig(asked, paper);
        final bar = dictationConfig(asked, paper, bar: true);
        for (final written in group) {
          if (written.id == asked.id) continue;
          final drawn = glyphInGroup(written, paper).strokes;
          if (drawn.length != model.strokes.length) continue;
          if (gradeDictation(model, drawn, config,
                  barConfig: bar, isBar: isShortBar)
              .ok) {
            accepted.add('${written.id} for ${asked.id}');
          }
        }
      }
      expect(accepted, isEmpty);
    });
  }
}
