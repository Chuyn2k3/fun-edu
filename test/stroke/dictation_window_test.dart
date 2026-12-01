import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/features/writing/ruled_paper.dart';
import 'package:funedu/learning/writing_ladder.dart';
import 'package:funedu/stroke/dictation_window.dart';
import 'package:funedu/stroke/glyph.dart';

Glyph _load(String id) => Glyph.fromJson(
      jsonDecode(File('assets/glyphs/$id.json').readAsStringSync())
          as Map<String, dynamic>,
    );

List<Glyph> _ladder(String prefix) => [
      for (final id in writingLadder)
        if (id.startsWith(prefix)) _load(id),
    ];

void main() {
  test('dictationGroupOf sorts glyph ids', () {
    expect(dictationGroupOf('so-3'), DictationGroup.digit);
    expect(dictationGroupOf('chu-b'), DictationGroup.lower);
    expect(dictationGroupOf('hoa-a'), DictationGroup.capital);
    expect(dictationGroupOf('net-xien'), isNull);
    expect(dictationGroupOf('dau-sac'), isNull);
  });

  for (final prefix in ['chu-', 'hoa-']) {
    final members = _ladder(prefix);

    test('$prefix: the group window contains every member window', () {
      final g = groupRuling(members)!;
      for (final m in members) {
        final r = m.ruling!;
        expect(r.windowX, greaterThanOrEqualTo(g.windowX - 1e-9));
        expect(r.windowY, greaterThanOrEqualTo(g.windowY - 1e-9));
        expect(r.windowX + r.windowSide,
            lessThanOrEqualTo(g.windowX + g.windowSide + 1e-9));
        expect(r.windowY + r.windowSide,
            lessThanOrEqualTo(g.windowY + g.windowSide + 1e-9));
      }
    });

    test('$prefix: members share cell and baseline', () {
      final first = members.first.ruling!;
      for (final m in members) {
        expect(m.ruling!.cell, first.cell, reason: m.id);
        expect(m.ruling!.baseline, first.baseline, reason: m.id);
      }
    });

    test('$prefix: round trip back to the glyph window', () {
      final group = groupRuling(members);
      for (final m in members) {
        final inGroup = glyphInGroup(m, group);
        final own = m.inWindow();
        for (var i = 0; i < own.strokes.length; i++) {
          final back = groupToGlyphWindow(inGroup.strokes[i], m, group);
          for (var j = 0; j < own.strokes[i].points.length; j++) {
            expect(back.points[j].x, closeTo(own.strokes[i].points[j].x, 1e-9));
            expect(back.points[j].y, closeTo(own.strokes[i].points[j].y, 1e-9));
          }
        }
      }
    });
  }

  test('every lowercase letter shows the same ô li lines', () {
    final members = _ladder('chu-');
    final group = groupRuling(members);
    final o = glyphInGroup(_load('chu-o'), group).ruling!;
    final b = glyphInGroup(_load('chu-b'), group).ruling!;
    expect(RuledPaper.horizontalLines(o), RuledPaper.horizontalLines(b));
  });

  test('digits have no ruling: the glyph window is used as is', () {
    final digits = _ladder('so-');
    expect(groupRuling(digits), isNull);
    final three = _load('so-3');
    expect(glyphInGroup(three, null), three.inWindow());
    final s = three.strokes.first;
    expect(groupToGlyphWindow(s, three, null), s);
  });
}
