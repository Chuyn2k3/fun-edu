import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/explore/geography_generator.dart';
import 'package:funedu/explore/geography_level.dart';
import 'package:funedu/features/explore/geography_session_screen.dart';
import 'package:funedu/progress/progress_repository.dart';
import 'package:funedu/ui/widgets/shake_on_seq.dart';
import 'package:funedu/ui/widgets/speech_bubble.dart';
import 'package:funedu/voice/speaker.dart';

class _SpySpeaker implements MultilingualSpeaker {
  final spoken = <String>[];
  @override
  Future<void> speak(String text) async => spoken.add(text);
  @override
  Future<void> speakWithLanguage(String text, String language) async =>
      spoken.add(text);
  @override
  Future<void> stop() async {}
}

/// Serves every asset except geography pictures, which fail to load.
class _BrokenGeoBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) {
    if (key.contains('/explore/geo-')) {
      throw FlutterError('broken $key');
    }
    return rootBundle.load(key);
  }
}

void _setSize(WidgetTester t, double w, double h) {
  t.view.physicalSize = Size(w, h);
  t.view.devicePixelRatio = 1.0;
  addTearDown(() {
    t.view.resetPhysicalSize();
    t.view.resetDevicePixelRatio();
  });
}

const _seed = 1;
const _levelIndex = 4; // mien-trung: mixes clue questions

Future<_SpySpeaker> _pump(
  WidgetTester t, {
  void Function(int, int)? onCompleted,
  double textScale = 1.0,
  AssetBundle? bundle,
  int level = _levelIndex,
  bool reduceMotion = false,
}) async {
  final speaker = _SpySpeaker();
  Widget screen = GeographySessionScreen(
    level: geographyLevels[level],
    random: Random(_seed),
    onCompleted: onCompleted ?? (_, __) {},
  );
  if (bundle != null) {
    screen = DefaultAssetBundle(bundle: bundle, child: screen);
  }
  await t.pumpWidget(ProviderScope(
    overrides: [
      speakerProvider.overrideWithValue(speaker),
      homeSummaryProvider.overrideWith((_) async => const HomeSummary(
          totalStars: 3, learnedDaysThisWeek: 1, masteredWriting: 0)),
    ],
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reduceMotion),
        child: child!,
      ),
      home: screen,
    ),
  ));
  await t.pump();
  return speaker;
}

final _expected =
    generateGeographyQuestions(geographyLevels[_levelIndex], Random(_seed));

Future<void> _tapChoice(WidgetTester t, int i) async {
  final f = find.byKey(ValueKey('geo-choice-$i'));
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pump();
}

Duration _pauseAfter(int i) {
  final a = _expected[i].answer;
  return geographyAnswerPause('${a.speech}. ${a.fact}');
}

Future<void> _answerAll(WidgetTester t, {int from = 0}) async {
  for (var i = from; i < 5; i++) {
    await _tapChoice(t, _expected[i].correctIndex);
    await t.pump(_pauseAfter(i));
  }
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  test('the pause after a right answer lets Chíp finish the sentence', () {
    const short = 'Núi. Cao.';
    const long = 'Hồ Gươm. Hồ nước ở Hà Nội, giữa hồ có Tháp Rùa.';
    expect(geographyAnswerPause(short), const Duration(milliseconds: 1600));
    // ~13 syllables at the slow kid voice: about 4 s, never cut at 1.6 s.
    expect(
        geographyAnswerPause(long).inMilliseconds, greaterThanOrEqualTo(4000));
    expect(geographyAnswerPause('a ' * 200), const Duration(seconds: 8));
  });

  testWidgets('with an instant voice the next question comes after 1.6 s',
      (t) async {
    _setSize(t, 390, 844);
    final speaker = await _pump(t);
    await _tapChoice(t, _expected[0].correctIndex);
    await t.pump(const Duration(milliseconds: 1500));
    expect(speaker.spoken.last, isNot(_expected[1].speech));
    await t.pump(const Duration(milliseconds: 100));
    expect(speaker.spoken.last, _expected[1].speech);
  });

  testWidgets('wrong then right counts no first-try', (t) async {
    _setSize(t, 390, 844);
    int? first, total;
    await _pump(t, onCompleted: (f, n) {
      first = f;
      total = n;
    });
    await _tapChoice(t, (_expected[0].correctIndex + 1) % 3);
    expect(find.textContaining('Thử lại nhé!'), findsOneWidget);
    await _answerAll(t);
    expect((first, total), (4, 5));
  });

  testWidgets('all right first time, first line asks "Đâu là" or a clue',
      (t) async {
    _setSize(t, 390, 844);
    int? first;
    final speaker = await _pump(t, onCompleted: (f, _) => first = f);
    expect(speaker.spoken.first, _expected[0].speech);
    await _answerAll(t);
    expect(first, 5);
  });

  testWidgets('pick-image levels open with "Đâu là"', (t) async {
    _setSize(t, 390, 844);
    final speaker = await _pump(t, level: 0);
    expect(speaker.spoken.first, startsWith('Đâu là '));
  });

  testWidgets('right answer reads the name and the fact', (t) async {
    _setSize(t, 390, 844);
    final speaker = await _pump(t);
    await _tapChoice(t, _expected[0].correctIndex);
    final a = _expected[0].answer;
    expect(speaker.spoken.last, '${a.speech}. ${a.fact}');
    expect(find.text('${a.name}! ${a.fact}'), findsOneWidget);
  });

  testWidgets('double tap on the right answer advances once', (t) async {
    _setSize(t, 390, 844);
    var calls = 0;
    final speaker = await _pump(t, onCompleted: (_, __) => calls++);
    await _tapChoice(t, _expected[0].correctIndex);
    await _tapChoice(t, _expected[0].correctIndex);
    await t.pump(_pauseAfter(0));
    expect(speaker.spoken.last, _expected[1].speech);
    expect(find.text(_expected[1].prompt), findsOneWidget);
    await _answerAll(t, from: 1);
    await t.pump(const Duration(seconds: 3));
    expect(calls, 1);
  });

  testWidgets('tap during transition is ignored', (t) async {
    _setSize(t, 390, 844);
    await _pump(t);
    await _tapChoice(t, _expected[0].correctIndex);
    await _tapChoice(t, (_expected[0].correctIndex + 1) % 3);
    expect(find.textContaining('Thử lại nhé!'), findsNothing);
    await t.pump(_pauseAfter(0));
  });

  testWidgets('broken image shows the name tile', (t) async {
    _setSize(t, 390, 844);
    await _pump(t, bundle: _BrokenGeoBundle());
    await t.pumpAndSettle();
    for (final c in _expected[0].choices) {
      expect(find.text(c.name), findsWidgets);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('speaker button after a right answer repeats the fact',
      (t) async {
    _setSize(t, 390, 844);
    final speaker = await _pump(t);
    await _tapChoice(t, _expected[0].correctIndex);
    await t.tap(find.byKey(const ValueKey('geo-speaker')));
    await t.pump();
    final a = _expected[0].answer;
    expect(speaker.spoken.last, '${a.speech}. ${a.fact}');
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('speaker button repeats the question', (t) async {
    _setSize(t, 390, 844);
    final speaker = await _pump(t);
    await t.tap(find.byKey(const ValueKey('geo-speaker')));
    await t.pump();
    expect(speaker.spoken, [_expected[0].speech, _expected[0].speech]);
  });

  for (final (size, scale) in const [
    (Size(375, 667), 2.0),
    (Size(390, 844), 1.0),
    (Size(820, 1180), 1.0),
    (Size(1180, 820), 1.0),
  ]) {
    testWidgets('lays out cleanly at $size, text x$scale', (t) async {
      _setSize(t, size.width, size.height);
      await _pump(t, textScale: scale);
      expect(t.takeException(), isNull);
      final tile = t.getSize(find.byKey(const ValueKey('geo-choice-0')));
      expect(tile.width,
          greaterThanOrEqualTo(size.shortestSide >= 600 ? 140 : 96));
    });
  }

  group('bigger pictures and feedback', () {
    testWidgets('390x844: two pictures on top, one centred below, big',
        (t) async {
      _setSize(t, 390, 844);
      await _pump(t);
      await t.pump(const Duration(milliseconds: 600));
      final r = [
        for (var i = 0; i < 3; i++)
          t.getRect(find.byKey(ValueKey('geo-choice-$i')))
      ];
      expect(r[0].top, closeTo(r[1].top, 1));
      expect(r[2].top, greaterThan(r[0].bottom));
      expect(r[2].center.dx, closeTo(195, 2));
      expect(r[0].width, greaterThanOrEqualTo(150));
    });

    testWidgets('a right answer pops up the answer card, others fade',
        (t) async {
      _setSize(t, 390, 844);
      await _pump(t);
      await t.pump(const Duration(milliseconds: 600));
      final right = _expected[0].correctIndex;
      await _tapChoice(t, right);
      await t.pump(const Duration(milliseconds: 400));
      final reveal = find.byKey(const ValueKey('explore-reveal'));
      expect(reveal, findsOneWidget);
      expect(
          find.descendant(
              of: reveal, matching: find.text(_expected[0].answer.name)),
          findsOneWidget);
      final other = (right + 1) % 3;
      final fade = t.widget<AnimatedOpacity>(find.ancestor(
          of: find.byKey(ValueKey('geo-choice-$other')),
          matching: find.byType(AnimatedOpacity)));
      expect(fade.opacity, lessThan(1));
    });

    testWidgets('a wrong pick shakes that picture', (t) async {
      _setSize(t, 390, 844);
      await _pump(t);
      await t.pump(const Duration(milliseconds: 600));
      final wrong = (_expected[0].correctIndex + 1) % 3;
      final f = find.byKey(ValueKey('geo-choice-$wrong'));
      expect(find.ancestor(of: f, matching: find.byType(ShakeOnSeq)),
          findsOneWidget);
      // Chíp's longer line can move the pictures down: compare x only.
      double centreX() => t.getCenter(f).dx;
      final before = centreX();
      await _tapChoice(t, wrong);
      await t.pump(const Duration(milliseconds: 60));
      expect(centreX(), isNot(closeTo(before, 0.5)));
      await t.pump(const Duration(milliseconds: 500));
      expect(centreX(), closeTo(before, 0.01));
    });

    testWidgets('reduce motion: the answer card is there at once', (t) async {
      _setSize(t, 390, 844);
      await _pump(t, reduceMotion: true);
      await _tapChoice(t, _expected[0].correctIndex);
      final reveal = find.byKey(const ValueKey('explore-reveal'));
      expect(reveal, findsOneWidget);
      // One frame for the scroll's ensureVisible; then nothing animates.
      await t.pump();
      expect(t.binding.hasScheduledFrame, isFalse);
      expect(find.byKey(const ValueKey('explore-reveal')), findsOneWidget);
    });

    testWidgets('island scenery fills the empty bottom when there is room',
        (t) async {
      _setSize(t, 390, 844);
      await _pump(t);
      final scenery = find.byKey(const ValueKey('explore-scenery'));
      expect(scenery, findsOneWidget);
      expect(find.descendant(of: scenery, matching: find.byType(Semantics)),
          findsNothing);
    });

    testWidgets('no scenery and no overflow on a small phone', (t) async {
      _setSize(t, 320, 568);
      await _pump(t);
      await t.pump(const Duration(milliseconds: 600));
      expect(t.takeException(), isNull);
      expect(find.byKey(const ValueKey('explore-scenery')), findsNothing);
    });
  });

  group('long facts and small screens', () {
    for (final (size, scale) in const [
      (Size(320, 568), 1.0),
      (Size(320, 568), 1.3),
      (Size(320, 568), 2.0),
      (Size(375, 667), 2.0),
    ]) {
      testWidgets('a whole round at $size x$scale: no overflow, all reachable',
          (t) async {
        _setSize(t, size.width, size.height);
        var done = false;
        await _pump(t, textScale: scale, onCompleted: (_, __) => done = true);
        await _answerAll(t);
        expect(t.takeException(), isNull);
        expect(done, isTrue);
      });
    }

    for (final size in const [
      Size(320, 568),
      Size(375, 667),
      Size(390, 844),
      Size(1180, 820),
    ]) {
      testWidgets('the answer card leaves Chíp\'s fact readable at $size',
          (t) async {
        _setSize(t, size.width, size.height);
        await _pump(t);
        await _tapChoice(t, _expected[0].correctIndex);
        await t.pump(const Duration(milliseconds: 400));
        final bubble = t.getRect(find.byType(SpeechBubble));
        final card = t.getRect(find.byKey(const ValueKey('explore-reveal')));
        expect(bubble.overlaps(card), isFalse,
            reason: 'bubble $bubble card $card');
      });
    }
  });
}
