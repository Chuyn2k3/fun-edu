import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/data/app_database.dart';
import 'package:funedu/features/dictation/dictation_item.dart';
import 'package:funedu/features/dictation/syllable_item.dart';
import 'package:funedu/features/trace/trace_pad.dart';
import 'package:funedu/profile/kid_repository.dart';
import 'package:funedu/stroke/dictation_window.dart';
import 'package:funedu/stroke/geometry.dart';
import 'package:funedu/stroke/glyph.dart';
import 'package:funedu/stroke/syllable.dart';
import 'package:funedu/voice/speaker.dart';

import '../../voice/fake_speaker.dart';

Glyph _load(String id) => Glyph.fromJson(
      jsonDecode(File('assets/glyphs/$id.json').readAsStringSync())
          as Map<String, dynamic>,
    );

final _glyphs = {
  for (final id in [
    'chu-c', 'chu-a', 'chu-o', 'dau-sac', //
    'chu-t', 'chu-r', 'chu-aw', 'chu-n', 'chu-g',
  ])
    id: _load(id),
};

SyllableModel _model(String w) => buildSyllable(w, 'cờ a ca sắc cá', _glyphs,
    syllablePaperFor(const ['cá', 'có', 'trăng'], _glyphs));

class _Log {
  final wrong = <SyllableResult>[];
  final done = <SyllableItemOutcome>[];
}

Future<_Log> _pump(WidgetTester t,
    {Size size = const Size(390, 844),
    required FakeSpeaker speaker,
    String word = 'cá'}) async {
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
                builder: (_) => SyllableItem(
                  model: _model(word),
                  step: 1,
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

List<Stroke> _strokes(SyllableModel m, {bool mark = true}) => [
      for (final g in m.letters) ...glyphInGroup(g, m.paper).strokes,
      if (mark && m.mark != null) ...glyphInGroup(m.mark!, m.paper).strokes,
    ];

Future<void> _write(WidgetTester t, List<Stroke> strokes) async {
  for (final s in strokes) {
    await _trace(t, s);
  }
  await t.tap(find.text('Xong'));
  await t.pump();
}

void main() {
  test('syllableMessage has one line per error', () {
    final m = _model('cá');
    String say(SyllableError e, {int? letter}) => syllableMessage(
        SyllableResult(ok: false, error: e, letterIndex: letter), m);
    expect(say(SyllableError.forgotMark), 'Bé quên dấu sắc rồi!');
    expect(say(SyllableError.missingStrokes),
        'Tiếng này còn thiếu nét. Bé viết lại nhé!');
    expect(say(SyllableError.extraStrokes),
        'Tiếng này thừa nét rồi. Bé viết lại nhé!');
    expect(say(SyllableError.wrongLetter, letter: 0),
        'Chữ cờ chưa đúng. Bé xem Chíp viết nhé!');
    expect(say(SyllableError.misplacedMark), 'Dấu sắc đặt trên chữ a nhé!');
    expect(say(SyllableError.wrongMark),
        'Dấu sắc chưa đúng. Bé xem Chíp viết nhé!');
  });

  testWidgets('opens with the word, hides it, "Nghe lại" spells it', (t) async {
    final speaker = FakeSpeaker();
    await _pump(t, speaker: speaker);
    expect(speaker.spoken.first, 'Bé viết tiếng cá nhé!');
    expect(find.text('Nghe – viết tiếng'), findsOneWidget);
    expect(find.textContaining('cá'), findsOneWidget); // only Chíp's line
    expect(find.byKey(const ValueKey('syllable-band')), findsOneWidget);
    await t.tap(find.text('Nghe lại'));
    await t.pump();
    expect(speaker.spoken.last, 'cá. cờ a ca sắc cá');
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

  testWidgets('a right syllable is praised, then done', (t) async {
    final speaker = FakeSpeaker();
    final log = await _pump(t, speaker: speaker);
    await _write(t, _strokes(_model('cá')));
    expect(speaker.spoken.last, 'Đúng rồi! Bé viết tiếng cá đẹp lắm!');
    expect(log.done, isEmpty);
    await t.pump(const Duration(milliseconds: 1300));
    expect(log.done.single.correct, isTrue);
  });

  testWidgets('a forgotten mark: its line, onWrong, then the mark flashes',
      (t) async {
    final speaker = FakeSpeaker();
    final log = await _pump(t, speaker: speaker);
    await _write(t, _strokes(_model('cá'), mark: false));
    expect(speaker.spoken.last, 'Bé quên dấu sắc rồi!');
    expect(log.wrong.single.error, SyllableError.forgotMark);
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('dictation-flash')), findsOneWidget);
  });

  testWidgets('three misses: trace the model, then done not correct',
      (t) async {
    final speaker = FakeSpeaker();
    final log = await _pump(t, speaker: speaker);
    for (var i = 0; i < 3; i++) {
      await _write(t, _strokes(_model('có')));
      await t.pump(const Duration(seconds: 2));
    }
    expect(log.wrong, hasLength(3));
    expect(speaker.spoken.last, 'Bé tô lại tiếng mẫu nhé!');
    final model = _strokes(_model('cá'));
    expect(t.widget<TracePad>(find.byType(TracePad)).guide,
        hasLength(model.length));
    for (final s in model) {
      await _trace(t, s);
    }
    expect(speaker.spoken.last, 'Bé tô đẹp lắm!');
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1400)));
    await t.pump();
    expect(log.done.single.correct, isFalse);
  });

  testWidgets('leaving while waiting to move on leaves no timer behind',
      (t) async {
    final log = await _pump(t, speaker: FakeSpeaker());
    await _write(t, _strokes(_model('cá')));
    t.state<NavigatorState>(find.byType(Navigator)).pop();
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 10));
    expect(log.done, isEmpty);
  });

  test('the flash painter repaints only when something changed', () {
    final a = [_strokes(_model('cá')).first];
    final b = [_strokes(_model('cá')).first];
    expect(
        DictationFlashPainter(a, 0.5)
            .shouldRepaint(DictationFlashPainter(b, 0.5)),
        isFalse);
    expect(
        DictationFlashPainter(a, 0.5)
            .shouldRepaint(DictationFlashPainter(b, 0.6)),
        isTrue);
  });

  testWidgets('"trăng" fits a 375-wide phone and is graded right', (t) async {
    final speaker = FakeSpeaker();
    final log = await _pump(t,
        size: const Size(375, 667), speaker: speaker, word: 'trăng');
    expect(t.takeException(), isNull);
    final pad = t.getRect(find.byType(TracePad));
    expect(pad.left, greaterThanOrEqualTo(0));
    expect(pad.right, lessThanOrEqualTo(375));
    await _write(t, _strokes(_model('trăng')));
    expect(speaker.spoken.last, 'Đúng rồi! Bé viết tiếng trăng đẹp lắm!');
    await t.pump(const Duration(milliseconds: 1300));
    expect(log.done.single.correct, isTrue);
  });
}
