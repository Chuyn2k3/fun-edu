import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/features/setup/hello_trace_step.dart';
import 'package:funedu/stroke/geometry.dart';
import 'package:funedu/stroke/glyph.dart';
import 'package:funedu/stroke/glyph_repository.dart';
import 'package:funedu/ui/widgets/primary_button.dart';
import 'package:funedu/voice/speaker.dart';

import '../../voice/fake_speaker.dart';

/// One left-to-right stroke across the middle of the pad.
const _glyph = Glyph(
  id: helloGlyphId,
  label: 'Chữ o',
  strokes: [
    Stroke([
      Point2(0.2, 0.5),
      Point2(0.4, 0.5),
      Point2(0.6, 0.5),
      Point2(0.8, 0.5)
    ]),
  ],
);

Future<FakeSpeaker> _pump(WidgetTester t,
    {Size size = const Size(390, 844),
    VoidCallback? onDone,
    bool still = true}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final speaker = FakeSpeaker();
  await t.pumpWidget(ProviderScope(
    overrides: [
      speakerProvider.overrideWithValue(speaker),
      glyphProvider(helloGlyphId).overrideWith((ref) async => _glyph),
    ],
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size, disableAnimations: still),
        child: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: HelloTraceStep(onDone: onDone ?? () {}),
          ),
        ),
      ),
    ),
  ));
  await t.pump();
  await t.pump();
  return speaker;
}

Future<void> _draw(WidgetTester t, Offset from, Offset to) async {
  final pad = t.getRect(find.byKey(const ValueKey('hello-pad')));
  Offset at(Offset f) =>
      pad.topLeft + Offset(f.dx * pad.width, f.dy * pad.height);
  final g = await t.startGesture(at(from));
  for (var i = 1; i <= 8; i++) {
    await g.moveTo(Offset.lerp(at(from), at(to), i / 8)!);
  }
  await g.up();
  await t.pump();
}

void main() {
  for (final size in const [
    Size(320, 568),
    Size(390, 844),
    Size(1024, 1366),
    Size(1366, 1024)
  ]) {
    testWidgets('Chíp greets and the pad fits at $size', (t) async {
      final speaker = await _pump(t, size: size);
      expect(t.takeException(), isNull);
      expect(speaker.spoken, [helloGreeting]);
      expect(find.byKey(const ValueKey('hello-pad')), findsOneWidget);
      expect(t.getSize(find.byKey(const ValueKey('hello-skip'))).height,
          greaterThanOrEqualTo(48));
    });
  }

  testWidgets('a good stroke wins a sticker, then the kid calls the parents',
      (t) async {
    var done = 0;
    final speaker = await _pump(t, onDone: () => done++);
    // A green dot shows where to start.
    expect(find.byKey(const ValueKey('hello-start')), findsOneWidget);
    await _draw(t, const Offset(0.2, 0.5), const Offset(0.8, 0.5));
    expect(find.byKey(const ValueKey('hello-sticker')), findsOneWidget);
    expect(find.byKey(const ValueKey('hello-pad')), findsNothing);
    expect(find.byKey(const ValueKey('hello-start')), findsNothing);
    expect(speaker.spoken.last, helloPraise);
    expect(find.text('Chíp tặng bé nhãn dán đầu tiên!'), findsOneWidget);
    final call = find.text('Gọi ba mẹ nào!');
    expect(
        t.getSize(find.byType(PrimaryButton)).height, greaterThanOrEqualTo(64));
    await t.tap(call);
    expect(done, 1);
  });

  testWidgets('a wrong stroke gets a hint; the third miss still wins',
      (t) async {
    final speaker = await _pump(t);
    await _draw(t, const Offset(0.8, 0.5), const Offset(0.2, 0.5)); // backwards
    expect(find.byKey(const ValueKey('hello-sticker')), findsNothing);
    expect(find.text('Thử tô theo chiều mũi tên nhé!'), findsOneWidget);
    expect(speaker.spoken.last, 'Thử tô theo chiều mũi tên nhé!');
    await _draw(t, const Offset(0.8, 0.5), const Offset(0.2, 0.5));
    expect(find.byKey(const ValueKey('hello-sticker')), findsNothing);
    await _draw(t, const Offset(0.8, 0.5), const Offset(0.2, 0.5));
    expect(find.byKey(const ValueKey('hello-sticker')), findsOneWidget);
    expect(speaker.spoken.last, helloPraise);
  });

  testWidgets('parents can skip straight to their steps', (t) async {
    var done = 0;
    await _pump(t, onDone: () => done++);
    await t.tap(find.byKey(const ValueKey('hello-skip')));
    expect(done, 1);
  });

  testWidgets('the sticker pops in', (t) async {
    await _pump(t, still: false);
    await _draw(t, const Offset(0.2, 0.5), const Offset(0.8, 0.5));
    expect(find.byType(TweenAnimationBuilder<double>), findsOneWidget);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('under reduce motion the sticker just appears', (t) async {
    await _pump(t, still: true);
    await _draw(t, const Offset(0.2, 0.5), const Offset(0.8, 0.5));
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
  });
}
