import 'dart:math' as math;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/data/app_database.dart';
import 'package:funedu/features/game/fuel/fuel_screen.dart';
import 'package:funedu/features/trace/trace_pad.dart';
import 'package:funedu/game/data/game_repository.dart';
import 'package:funedu/game/fuel/fuel_rules.dart';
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

class _Env {
  _Env(this.db, this.kid, this.speaker);
  final AppDatabase db;
  final int kid;
  final FakeSpeaker speaker;
  Future<int> stars(WidgetTester t) async =>
      (await t.runAsync(() => GameRepository(db, kidId: kid).totalStars()))!;
}

Future<_Env> _setUp(WidgetTester t) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  final kid = (await t.runAsync(() async {
    final kid =
        await KidRepository(db).addKid(nickname: 'Na', avatar: 'a', age: 5);
    final repo = ProgressRepository(db, kidId: kid);
    for (final id in _ids) {
      await repo.recordGlyphCompleted(id, failedStrokes: 0);
    }
    return kid;
  }))!;
  return _Env(db, kid, FakeSpeaker());
}

Future<void> _open(WidgetTester t, _Env e, {bool still = false}) async {
  Widget app = MaterialApp(home: FuelScreen(rng: math.Random(1)));
  if (still) {
    app = MediaQuery(
        data: const MediaQueryData(disableAnimations: true), child: app);
  }
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(e.db),
        currentKidIdProvider.overrideWith((ref) async => e.kid),
        speakerProvider.overrideWithValue(e.speaker),
        glyphListProvider
            .overrideWith((ref) async => [for (final id in _ids) _glyph(id)]),
      ],
      child: app,
    ),
  );
  await t
      .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
  await t.pumpAndSettle();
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
    await Future<void>.delayed(const Duration(milliseconds: 20));
  });
  await t.pump();
}

Future<void> _write(WidgetTester t, {bool right = true}) async {
  await _trace(t, _line(right ? 0.3 : 0.7));
  await _trace(t, _line(right ? 0.7 : 0.3));
  await t.tap(find.text('Xong'));
  await t.pump();
  await t.pump(const Duration(seconds: 3));
}

Future<void> _settleLaunch(WidgetTester t) async {
  await t
      .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
  await t.pump(const Duration(seconds: 4));
  await t.pump();
}

void main() {
  testWidgets('eight right glyphs reach Saturn: 8 stars, once, and a record',
      (t) async {
    final e = await _setUp(t);
    final before = await e.stars(t);
    await _open(t, e);
    for (var i = 0; i < 8; i++) {
      await _write(t);
    }
    await _settleLaunch(t);
    expect(find.text('Tên lửa bay tới Sao Thổ!'), findsOneWidget);
    expect(find.text('Kỷ lục mới!'), findsOneWidget);
    expect(await e.stars(t), before + 8);
    await _settleLaunch(t);
    expect(await e.stars(t), before + 8);
  });

  testWidgets('every glyph missed twice: a small hop, no stars', (t) async {
    final e = await _setUp(t);
    final before = await e.stars(t);
    await _open(t, e);
    for (var i = 0; i < 8; i++) {
      await _write(t, right: false);
      await _write(t, right: false);
    }
    await _settleLaunch(t);
    expect(
        find.text('Tên lửa bay lên một chút rồi! Lần sau mình nạp thêm nhé!'),
        findsOneWidget);
    expect(find.text('Kỷ lục mới!'), findsNothing);
    expect(await e.stars(t), before);
  });

  testWidgets('the same milestone again is no new record; "Chơi tiếp" restarts',
      (t) async {
    final e = await _setUp(t);
    await t.runAsync(() => GameRepository(e.db, kidId: e.kid)
        .recordFuelReach(FuelMilestone.saturn));
    await _open(t, e, still: true);
    for (var i = 0; i < 8; i++) {
      await _write(t);
    }
    await _settleLaunch(t);
    expect(find.text('Tên lửa bay tới Sao Thổ!'), findsOneWidget);
    expect(find.text('Kỷ lục mới!'), findsNothing);
    await t.tap(find.text('Chơi tiếp'));
    await t.pumpAndSettle();
    expect(find.text('Nạp nhiên liệu'), findsOneWidget);
    expect((t.state(find.byType(FuelScreen)) as dynamic).currentGlyphId,
        isNotNull);
  });

  testWidgets('leaving mid-round adds no stars', (t) async {
    final e = await _setUp(t);
    final before = await e.stars(t);
    await _open(t, e);
    await _write(t);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
    expect(await e.stars(t), before);
  });
}
