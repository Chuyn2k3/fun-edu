import 'dart:math' as math;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/billing/unlock_store.dart';
import 'package:funedu/data/app_database.dart';
import 'package:funedu/features/dictation/dictation_screen.dart';
import 'package:funedu/features/trace/trace_pad.dart';
import 'package:funedu/profile/kid_repository.dart';
import 'package:funedu/progress/progress_repository.dart';
import 'package:funedu/stroke/geometry.dart';
import 'package:funedu/stroke/glyph.dart';
import 'package:funedu/stroke/glyph_repository.dart';
import 'package:funedu/voice/speaker.dart';

import '../../voice/fake_speaker.dart';

Stroke _line(double y) =>
    Stroke([for (var i = 0; i <= 10; i++) Point2(0.1 + 0.08 * i, y)]);

const _ids = ['so-1', 'chu-a', 'hoa-a'];

Glyph _glyph(String id) =>
    Glyph(id: id, label: id, speech: id, strokes: [_line(0.3), _line(0.7)]);

Future<AppDatabase> _pump(WidgetTester t) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  await t.runAsync(() async {
    final repo = ProgressRepository(db, kidId: 1);
    for (final id in _ids) {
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
        glyphListProvider
            .overrideWith((ref) async => [for (final id in _ids) _glyph(id)]),
      ],
      child: MaterialApp(home: DictationScreen(rng: math.Random(1))),
    ),
  );
  await t
      .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
  await t.pumpAndSettle();
  return db;
}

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
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });
  await t.pump();
}

Future<void> _write(WidgetTester t, {bool right = true}) async {
  await _trace(t, _line(right ? 0.3 : 0.7));
  await _trace(t, _line(right ? 0.7 : 0.3));
  await t.tap(find.text('Xong'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 1300));
  // Let the database writes finish.
  await t
      .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
  await t.pumpAndSettle();
}

Future<List<StrokeAttempt>> _attempts(WidgetTester t, AppDatabase db) async =>
    (await t.runAsync(() => db.select(db.strokeAttempts).get()))!;

void main() {
  testWidgets('three right glyphs: 3/3, logged strokes and notebook pages',
      (t) async {
    final db = await _pump(t);
    final before = (await _attempts(t, db)).length;
    final progressBefore =
        await t.runAsync(() => db.select(db.glyphProgress).get());
    for (var i = 0; i < 3; i++) {
      await _write(t);
    }
    expect(find.text('Bé viết đúng 3/3 chữ!'), findsOneWidget);
    for (final label in ['Chơi tiếp', 'Về bản đồ']) {
      expect(t.getSize(find.text(label)).height, greaterThan(0));
    }
    final added = (await _attempts(t, db)).skip(before).toList();
    expect(added, hasLength(6));
    expect(added.every((a) => a.ok), isTrue);
    for (final id in _ids) {
      expect(added.where((a) => a.glyphId == id).map((a) => a.strokeIndex),
          [0, 1]);
    }
    final pages = (await t.runAsync(() => db.select(db.notebookPages).get()))!;
    expect(pages.map((p) => p.glyphId).toSet(), _ids.toSet());
    expect(pages.every((p) => p.mistakes == 0), isTrue);
    final progressAfter =
        await t.runAsync(() => db.select(db.glyphProgress).get());
    expect(progressAfter, progressBefore);
  });

  testWidgets('a wrong "Xong" logs one wrong stroke', (t) async {
    final db = await _pump(t);
    final before = (await _attempts(t, db)).length;
    await _trace(t, _line(0.7));
    await _trace(t, _line(0.3));
    await t.tap(find.text('Xong'));
    await t.pump();
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pump(const Duration(seconds: 2));
    final added = (await _attempts(t, db)).skip(before).toList();
    expect(added, hasLength(1));
    expect(added.single.ok, isFalse);
    expect(added.single.strokeIndex, 0);
  });

  testWidgets('"Chơi tiếp" brings back the glyph that was missed', (t) async {
    await _pump(t);
    String current() =>
        (t.state(find.byType(DictationScreen)) as dynamic).currentGlyphId
            as String;
    final missed = current();
    for (var i = 0; i < 3; i++) {
      await _write(t, right: false);
      await t.pump(const Duration(seconds: 2));
    }
    // Third miss: trace the model to move on.
    await _trace(t, _line(0.3));
    await _trace(t, _line(0.7));
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1400)));
    await t.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await _write(t);
    }
    expect(find.text('Bé viết đúng 2/3 chữ!'), findsOneWidget);
    await t.tap(find.text('Chơi tiếp'));
    await t.pumpAndSettle();
    expect(current(), missed);
  });

  testWidgets('every wrong "Xong" counts as one mistake on the notebook page',
      (t) async {
    final db = await _pump(t);
    final before = (await _attempts(t, db)).length;
    final id = (t.state(find.byType(DictationScreen)) as dynamic).currentGlyphId
        as String;
    // Second stroke wrong (index 1), then written right.
    await _trace(t, _line(0.3));
    await _trace(t, Stroke(_line(0.7).points.reversed.toList()));
    await t.tap(find.text('Xong'));
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    await _write(t);
    final added = (await _attempts(t, db)).skip(before).toList();
    expect(added.first.ok, isFalse);
    expect(added.first.strokeIndex, 0);
    final page = (await t.runAsync(() => (db.select(db.notebookPages)
          ..where((p) => p.glyphId.equals(id)))
        .getSingle()))!;
    expect(page.mistakes, 1);
  });
}
