import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/data/app_database.dart';
import 'package:funedu/features/dictation/dictation_item.dart';
import 'package:funedu/features/trace/trace_pad.dart';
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

/// Holds every line until [finish] is called.
class _HeldSpeaker extends FakeSpeaker {
  final _pending = <Completer<void>>[];

  @override
  Future<void> speak(String text) {
    spoken.add(text);
    final c = Completer<void>();
    _pending.add(c);
    return c.future;
  }

  void finish() {
    for (final c in _pending) {
      if (!c.isCompleted) c.complete();
    }
    _pending.clear();
  }
}

class _Log {
  final wrong = <DictationResult>[];
  final done = <DictationItemOutcome>[];
}

Future<_Log> _pump(WidgetTester t,
    {Size size = const Size(390, 844), required FakeSpeaker speaker}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  final log = _Log();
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
                builder: (_) => DictationItem(
                  glyph: _glyph,
                  group: null,
                  step: 2,
                  totalSteps: 5,
                  onWrong: log.wrong.add,
                  onDone: log.done.add,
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
  return log;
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

Future<void> _done(WidgetTester t) async {
  await t.tap(find.text('Xong'));
  await t.pump();
}

bool _enabled(WidgetTester t, String label) =>
    t
        .widget<DictationButton>(find.widgetWithText(DictationButton, label))
        .onTap !=
    null;

void main() {
  test('dictationMessage has one line per error', () {
    expect(
        dictationMessage(DictationError.missingStroke,
            index: 1, strokeCount: 3),
        'Chữ này còn thiếu nét. Bé xem nét số 2 nhé!');
    expect(
        dictationMessage(DictationError.extraStroke, index: 3, strokeCount: 3),
        'Chữ này chỉ có 3 nét thôi. Bé viết lại nhé!');
    expect(dictationMessage(DictationError.wrongSize, index: 0, strokeCount: 3),
        'Bé viết vừa trong ô li nhé!');
    expect(
        dictationMessage(DictationError.wrongOrder, index: 0, strokeCount: 3),
        'Nét số 1 phải viết trước cơ. Bé xem nhé!');
    expect(
        dictationMessage(DictationError.wrongDirection,
            index: 1, strokeCount: 3),
        'Nét số 2 bé viết ngược chiều rồi. Bé xem nhé!');
    for (final e in [DictationError.tooShort, DictationError.offPath]) {
      expect(dictationMessage(e, index: 2, strokeCount: 3),
          'Nét số 3 chưa giống. Bé xem Chíp viết nhé!');
    }
  });

  testWidgets('opens with the spoken name and hides the answer', (t) async {
    final speaker = FakeSpeaker();
    await _pump(t, speaker: speaker);
    expect(speaker.spoken.first, 'Bé viết hai nét nhé!');
    expect(find.text('Nghe – viết'), findsOneWidget);
    expect(find.textContaining('Hai nét'), findsNothing);
    expect(t.widget<TracePad>(find.byType(TracePad)).guide, isEmpty);
    expect(_enabled(t, 'Xong'), isFalse);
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

  testWidgets('a right glyph is praised, then done with its strokes',
      (t) async {
    final speaker = FakeSpeaker();
    final log = await _pump(t, speaker: speaker);
    await _trace(t, _line(0.3));
    await _trace(t, _line(0.7));
    expect(_enabled(t, 'Xong'), isTrue);
    await _done(t);
    expect(speaker.spoken.last, 'Đúng rồi! Bé viết hai nét đẹp lắm!');
    expect(log.done, isEmpty);
    await t.pump(const Duration(milliseconds: 1300));
    expect(log.done, hasLength(1));
    expect(log.done.single.correct, isTrue);
    expect(log.done.single.glyphStrokes, hasLength(2));
    expect(
        log.done.single.glyphStrokes.first.points.first.y, closeTo(0.3, 0.02));
  });

  testWidgets('swapped strokes: wrongOrder line, onWrong once', (t) async {
    final speaker = FakeSpeaker();
    final log = await _pump(t, speaker: speaker);
    await _trace(t, _line(0.7));
    await _trace(t, _line(0.3));
    await _done(t);
    expect(speaker.spoken.last, 'Nét số 1 phải viết trước cơ. Bé xem nhé!');
    expect(log.wrong, hasLength(1));
    expect(log.wrong.single.error, DictationError.wrongOrder);
    await t.pump(const Duration(seconds: 2));
    expect(log.done, isEmpty);
  });

  testWidgets('three misses show the model to trace, then done not correct',
      (t) async {
    final speaker = FakeSpeaker();
    final log = await _pump(t, speaker: speaker);
    for (var i = 0; i < 3; i++) {
      await _trace(t, _line(0.7));
      await _trace(t, _line(0.3));
      await _done(t);
      await t.pump(const Duration(seconds: 2));
    }
    expect(log.wrong, hasLength(3));
    expect(speaker.spoken.last, 'Bé tô lại chữ mẫu nhé!');
    expect(t.widget<TracePad>(find.byType(TracePad)).guide, hasLength(2));
    await _trace(t, _line(0.3));
    await _trace(t, _line(0.7));
    expect(speaker.spoken.last, 'Bé tô đẹp lắm!');
    // The last stroke ended inside runAsync, so its wait runs on real time.
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1400)));
    await t.pump();
    expect(log.done, hasLength(1));
    expect(log.done.single.correct, isFalse);
    expect(log.done.single.glyphStrokes, isEmpty);
  });

  testWidgets('leaving while waiting to move on leaves no timer behind',
      (t) async {
    final log = await _pump(t, speaker: FakeSpeaker());
    await _trace(t, _line(0.3));
    await _trace(t, _line(0.7));
    await _done(t);
    final nav = t.state<NavigatorState>(find.byType(Navigator));
    nav.pop();
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 10));
    expect(log.done, isEmpty);
  });

  testWidgets('no model flash over strokes the child already rewrote',
      (t) async {
    final speaker = _HeldSpeaker();
    await _pump(t, speaker: speaker);
    speaker.finish();
    await _trace(t, _line(0.7));
    await _trace(t, _line(0.3));
    await _done(t);
    // The child starts again while Chíp is still talking.
    await _trace(t, _line(0.3));
    speaker.finish();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('dictation-flash')), findsNothing);
  });

  testWidgets('a wrong glyph flashes its wrong stroke after Chíp speaks',
      (t) async {
    final speaker = _HeldSpeaker();
    await _pump(t, speaker: speaker);
    speaker.finish();
    await _trace(t, _line(0.7));
    await _trace(t, _line(0.3));
    await _done(t);
    expect(find.byKey(const ValueKey('dictation-flash')), findsNothing);
    speaker.finish();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('dictation-flash')), findsOneWidget);
  });

  testWidgets('turning the tablet keeps the strokes and Chíp\'s line',
      (t) async {
    final speaker = FakeSpeaker();
    await _pump(t, size: const Size(1024, 1366), speaker: speaker);
    await _trace(t, _line(0.3));
    t.view.physicalSize = const Size(1366, 1024);
    await t.pumpAndSettle();
    expect(t.widget<TracePad>(find.byType(TracePad)).inked, hasLength(1));
    expect(find.text('Bé viết hai nét nhé!'), findsOneWidget);
    expect(speaker.spoken, ['Bé viết hai nét nhé!']);
  });
}
