import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/data/app_database.dart';
import 'package:funedu/features/dictation/dictation_item.dart';
import 'package:funedu/features/game/fuel/fuel_item.dart';
import 'package:funedu/features/trace/trace_pad.dart';
import 'package:funedu/features/writing/ruled_paper.dart';
import 'package:funedu/profile/kid_repository.dart';
import 'package:funedu/stroke/dictation.dart';
import 'package:funedu/stroke/geometry.dart';
import 'package:funedu/stroke/glyph.dart';
import 'package:funedu/voice/speaker.dart';

import '../../voice/fake_speaker.dart';

Stroke _line(double y) =>
    Stroke([for (var i = 0; i <= 10; i++) Point2(0.1 + 0.08 * i, y)]);

final _glyph = Glyph(
  id: 'hai-net',
  label: 'Hai nét',
  speech: 'hai nét',
  strokes: [_line(0.3), _line(0.7)],
);

Future<List<(double, bool)>> _pump(WidgetTester t,
    {Size size = const Size(390, 844), required FakeSpeaker speaker}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  final done = <(double, bool)>[];
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        currentKidIdProvider.overrideWith((ref) async => 1),
        speakerProvider.overrideWithValue(speaker),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => FuelItem(
                  glyph: _glyph,
                  group: null,
                  step: 3,
                  fuel: 2,
                  onDone: (g, f) => done.add((g, f)),
                ),
              )),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  return done;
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
    await Future<void>.delayed(const Duration(milliseconds: 30));
  });
  await t.pump();
}

Future<void> _write(WidgetTester t, {bool right = true}) async {
  await _trace(t, _line(right ? 0.3 : 0.7));
  await _trace(t, _line(right ? 0.7 : 0.3));
  await t.tap(find.text('Xong'));
  await t.pump();
}

void main() {
  testWidgets('opens with Chíp naming the glyph, a tank and big buttons',
      (t) async {
    final speaker = FakeSpeaker();
    await _pump(t, speaker: speaker);
    expect(speaker.spoken.first, 'Nạp hai nét nào!');
    expect(find.text('Nạp nhiên liệu'), findsOneWidget);
    expect(find.byKey(const ValueKey('fuel-tank')), findsOneWidget);
    for (final label in ['Nghe lại', 'Xóa', 'Xong']) {
      expect(t.getSize(find.widgetWithText(DictationButton, label)).height,
          greaterThanOrEqualTo(64));
    }
  });

  testWidgets('tablet buttons are at least 80 tall', (t) async {
    await _pump(t, size: const Size(1024, 1366), speaker: FakeSpeaker());
    for (final label in ['Nghe lại', 'Xóa', 'Xong']) {
      expect(t.getSize(find.widgetWithText(DictationButton, label)).height,
          greaterThanOrEqualTo(80));
    }
  });

  testWidgets('right first time: one notch', (t) async {
    final speaker = FakeSpeaker();
    final done = await _pump(t, speaker: speaker);
    await _write(t);
    expect(speaker.spoken.last, 'Tuyệt! Đầy một nấc!');
    // A second tap while waiting does nothing.
    await t.tap(find.text('Xong'));
    await t.pump(const Duration(milliseconds: 1300));
    expect(done, [(1.0, true)]);
  });

  testWidgets('wrong, then right: the mistake, a flash, then half a notch',
      (t) async {
    final speaker = FakeSpeaker();
    final done = await _pump(t, speaker: speaker);
    await _write(t, right: false);
    expect(speaker.spoken.last,
        dictationMessage(DictationError.wrongOrder, index: 0, strokeCount: 2));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('dictation-flash')), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await _write(t);
    expect(speaker.spoken.last, 'Được rồi! Thêm nửa nấc!');
    await t.pump(const Duration(milliseconds: 1300));
    expect(done, [(0.5, false)]);
  });

  testWidgets('wrong twice: Chíp shows it and moves on with no fuel',
      (t) async {
    final speaker = FakeSpeaker();
    final done = await _pump(t, speaker: speaker);
    await _write(t, right: false);
    await t.pump(const Duration(seconds: 2));
    await _write(t, right: false);
    expect(speaker.spoken.last, 'Chữ này đây, mình viết chữ khác nhé!');
    expect(t.widget<TracePad>(find.byType(TracePad)).guide, isEmpty);
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('dictation-flash')), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    expect(done, [(0.0, false)]);
  });

  testWidgets('leaving while waiting to move on leaves no timer behind',
      (t) async {
    final done = await _pump(t, speaker: FakeSpeaker());
    await _write(t);
    t.state<NavigatorState>(find.byType(Navigator)).pop();
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 10));
    expect(done, isEmpty);
  });

  group('model card', () {
    testWidgets('a "Mẫu" card shows the glyph above the paper on a phone',
        (t) async {
      await _pump(t, speaker: FakeSpeaker());
      final model = find.byKey(const ValueKey('fuel-model'));
      expect(model, findsOneWidget);
      expect(find.descendant(of: model, matching: find.text('Mẫu')),
          findsOneWidget);
      expect(t.getRect(model).bottom,
          lessThanOrEqualTo(t.getRect(find.byType(TracePad)).top));
      expect(t.getSize(model).height, greaterThanOrEqualTo(96));
    });

    testWidgets('fuel paper has ô li columns', (t) async {
      await _pump(t, speaker: FakeSpeaker());
      final papers = t.widgetList<RuledPaper>(find.byType(RuledPaper));
      expect(papers, isNotEmpty);
      expect(papers.every((p) => p.grid), isTrue);
    });

    testWidgets('tablet landscape: card sits on the paper corner, ink passes',
        (t) async {
      await _pump(t, size: const Size(1180, 820), speaker: FakeSpeaker());
      final model = t.getRect(find.byKey(const ValueKey('fuel-model')));
      final pad = t.getRect(find.byType(TracePad));
      expect(pad.overlaps(model), isTrue);
      final c = model.center;
      await t.runAsync(() async {
        final g = await t.startGesture(c);
        await g.moveBy(const Offset(120, 0));
        await g.moveBy(const Offset(120, 0));
        await g.up();
        await Future<void>.delayed(const Duration(milliseconds: 30));
      });
      await t.pump();
      expect(t.widget<TracePad>(find.byType(TracePad)).inked, hasLength(1));
    });

    for (final size in const [
      Size(320, 568),
      Size(1180, 820),
      Size(1024, 1366)
    ]) {
      testWidgets('no overflow at $size', (t) async {
        await _pump(t, size: size, speaker: FakeSpeaker());
        expect(t.takeException(), isNull);
      });
    }
  });
}
