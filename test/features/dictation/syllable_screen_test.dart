import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/billing/unlock_store.dart';
import 'package:funedu/data/app_database.dart';
import 'package:funedu/features/dictation/syllable_screen.dart';
import 'package:funedu/features/trace/trace_pad.dart';
import 'package:funedu/profile/kid_repository.dart';
import 'package:funedu/progress/progress_repository.dart';
import 'package:funedu/stroke/dictation_window.dart';
import 'package:funedu/stroke/geometry.dart';
import 'package:funedu/stroke/glyph.dart';
import 'package:funedu/stroke/glyph_repository.dart';
import 'package:funedu/stroke/syllable.dart';
import 'package:funedu/vietnamese/vietnamese_generator.dart';
import 'package:funedu/voice/speaker.dart';

import '../../voice/fake_speaker.dart';

final _glyphs = {
  for (final f in Directory('assets/glyphs').listSync())
    if (f.path.endsWith('.json'))
      f.uri.pathSegments.last.replaceAll('.json', ''): Glyph.fromJson(
          jsonDecode(File(f.path).readAsStringSync()) as Map<String, dynamic>),
};

final _paper =
    syllablePaperFor([for (final (w, _) in dictationSyllables) w], _glyphs);

Future<AppDatabase> _pump(WidgetTester t) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  await t.runAsync(() async {
    final repo = ProgressRepository(db, kidId: 1);
    // Enough for "ba", "cá" and "lá".
    for (final id in ['chu-b', 'chu-c', 'chu-l', 'chu-a', 'dau-sac']) {
      await repo.recordGlyphCompleted(id, failedStrokes: 0);
    }
  });
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        // Feature tests run on an unlocked app (billing has its own tests).
        isUnlockedProvider.overrideWithValue(true),
        databaseProvider.overrideWithValue(db),
        currentKidIdProvider.overrideWith((ref) async => 1),
        speakerProvider.overrideWithValue(FakeSpeaker()),
        glyphListProvider.overrideWith((ref) async => _glyphs.values.toList()),
      ],
      child: MaterialApp(home: SyllableDictationScreen(rng: math.Random(1))),
    ),
  );
  await t
      .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
  await t.pumpAndSettle();
  return db;
}

String _current(WidgetTester t) =>
    (t.state(find.byType(SyllableDictationScreen)) as dynamic).currentWord
        as String;

Future<void> _trace(WidgetTester t, Stroke s) async {
  final o = t.getTopLeft(find.byType(TracePad));
  final side = t.getSize(find.byType(TracePad)).width;
  Offset at(Point2 p) => o + Offset(p.x * side, p.y * side);
  await t.runAsync(() async {
    final g = await t.startGesture(at(s.points.first));
    for (final p in s.points.skip(1)) {
      await g.moveTo(at(p));
    }
    await g.up();
    await Future<void>.delayed(const Duration(milliseconds: 30));
  });
  await t.pump();
}

/// Writes the current word as [word] (the model of that word).
Future<void> _write(WidgetTester t, [String? word]) async {
  final m = buildSyllable(word ?? _current(t), '', _glyphs, _paper);
  for (final g in [...m.letters, if (m.mark != null) m.mark!]) {
    for (final s in glyphInGroup(g, _paper).strokes) {
      await _trace(t, s);
    }
  }
  await t.tap(find.text('Xong'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 1300));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('three right syllables: 3/3, nothing stored', (t) async {
    final db = await _pump(t);
    final before =
        (await t.runAsync(() => db.select(db.strokeAttempts).get()))!.length;
    for (var i = 0; i < 3; i++) {
      await _write(t);
    }
    expect(find.text('Bé viết đúng 3/3 tiếng!'), findsOneWidget);
    expect(find.text('Chơi tiếp'), findsOneWidget);
    expect(find.text('Về bản đồ'), findsOneWidget);
    final after =
        (await t.runAsync(() => db.select(db.strokeAttempts).get()))!.length;
    expect(after, before);
  });

  testWidgets('"Chơi tiếp" brings back the syllable that was missed',
      (t) async {
    await _pump(t);
    final missed = _current(t);
    final other = missed == 'ba' ? 'lá' : 'ba';
    for (var i = 0; i < 3; i++) {
      await _write(t, other);
      await t.pump(const Duration(seconds: 2));
    }
    final m = buildSyllable(missed, '', _glyphs, _paper);
    for (final g in [...m.letters, if (m.mark != null) m.mark!]) {
      for (final s in glyphInGroup(g, _paper).strokes) {
        await _trace(t, s);
      }
    }
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1400)));
    await t.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await _write(t);
    }
    expect(find.text('Bé viết đúng 2/3 tiếng!'), findsOneWidget);
    await t.tap(find.text('Chơi tiếp'));
    await t.pumpAndSettle();
    expect(_current(t), missed);
  });
}
