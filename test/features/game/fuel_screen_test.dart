import 'dart:io';
import 'dart:math' as math;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/billing/unlock_store.dart';
import 'package:funedu/data/app_database.dart';
import 'package:funedu/features/game/fuel/fuel_item.dart';
import 'package:funedu/features/game/fuel/fuel_launch.dart';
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

/// Saving stars takes a while, so the child can leave in the middle.
class _SlowRepo extends GameRepository {
  _SlowRepo(super.db, {required super.kidId});

  @override
  Future<int> addCosmicStars(int n) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    return super.addCosmicStars(n);
  }
}

class _Env {
  _Env(this.db, this.kid, this.speaker);
  final AppDatabase db;
  final int kid;
  final FakeSpeaker speaker;
  Future<int> stars(WidgetTester t) async =>
      (await t.runAsync(() => GameRepository(db, kidId: kid).totalStars()))!;
}

Future<_Env> _setUp(WidgetTester t, {List<String> traced = _ids}) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  final kid = (await t.runAsync(() async {
    final kid =
        await KidRepository(db).addKid(nickname: 'Na', avatar: 'a', age: 5);
    final repo = ProgressRepository(db, kidId: kid);
    for (final id in traced) {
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
        // Feature tests run on an unlocked app (billing has its own tests).
        isUnlockedProvider.overrideWithValue(true),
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

  testWidgets('opened directly with only 2 glyphs traced: locked, no round',
      (t) async {
    final e = await _setUp(t, traced: const ['so-1', 'chu-a']);
    await _open(t, e);
    expect(find.text('Bé tô thêm chữ để mở nhé!'), findsOneWidget);
    expect(
        (t.state(find.byType(FuelScreen)) as dynamic).currentGlyphId, isNull);
  });

  testWidgets('a double tap on "Chơi tiếp" still starts with the missed glyph',
      (t) async {
    final e = await _setUp(t);
    await _open(t, e, still: true);
    String current() =>
        (t.state(find.byType(FuelScreen)) as dynamic).currentGlyphId as String;
    final missed = current();
    await _write(t, right: false);
    await _write(t, right: false);
    for (var i = 1; i < 8; i++) {
      await _write(t);
    }
    await _settleLaunch(t);
    await t.tap(find.text('Chơi tiếp'));
    await t.tap(find.text('Chơi tiếp'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(current(), missed);
  });

  testWidgets('leaving while the round is being saved still refreshes Góc Chơi',
      (t) async {
    final e = await _setUp(t);
    final container = ProviderContainer(overrides: [
        // Feature tests run on an unlocked app (billing has its own tests).
        isUnlockedProvider.overrideWithValue(true),
      databaseProvider.overrideWithValue(e.db),
      currentKidIdProvider.overrideWith((ref) async => e.kid),
      speakerProvider.overrideWithValue(e.speaker),
      glyphListProvider
          .overrideWith((ref) async => [for (final id in _ids) _glyph(id)]),
      gameRepositoryProvider
          .overrideWith((ref) async => _SlowRepo(e.db, kidId: e.kid)),
    ]);
    addTearDown(container.dispose);
    final show = ValueNotifier(true);
    await t.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: ValueListenableBuilder<bool>(
          valueListenable: show,
          builder: (_, on, __) => on
              ? FuelScreen(rng: math.Random(1))
              : const Scaffold(body: Text('away')),
        ),
      ),
    ));
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pumpAndSettle();
    final before = container.read(gameDataRevisionProvider);
    for (var i = 0; i < 7; i++) {
      await _write(t);
    }
    await _trace(t, _line(0.3));
    await _trace(t, _line(0.7));
    await t.tap(find.text('Xong'));
    await t.pump(const Duration(milliseconds: 1300));
    // The round is being saved: the child leaves now.
    show.value = false;
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump();
    expect(container.read(gameDataRevisionProvider), greaterThan(before));
  });

  group('launch', () {
    Future<void> pumpLaunch(WidgetTester t, Size size,
        {bool still = false}) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [
        // Feature tests run on an unlocked app (billing has its own tests).
        isUnlockedProvider.overrideWithValue(true),speakerProvider.overrideWithValue(FakeSpeaker())],
        child: MediaQuery(
          data: MediaQueryData(size: size, disableAnimations: still),
          child: MaterialApp(
            home: FuelLaunch(
              rocketAsset: 'assets/images/game/rocket-orange.png',
              fuel: 6,
              newRecord: true,
              onAgain: () {},
              onBack: () {},
            ),
          ),
        ),
      ));
    }

    for (final size in const [Size(375, 667), Size(1366, 1024)]) {
      testWidgets('lays out at $size', (t) async {
        await pumpLaunch(t, size);
        await t.pump(const Duration(seconds: 3));
        expect(t.takeException(), isNull);
        expect(find.text('Tên lửa bay tới Sao Hỏa!'), findsOneWidget);
        expect(find.text('Kỷ lục mới!'), findsOneWidget);
      });
    }

    testWidgets('reduce motion: the rocket is already where it ends',
        (t) async {
      await pumpLaunch(t, const Size(390, 844), still: true);
      await t.pump();
      final rocket = find
          .byType(Image)
          .evaluate()
          .map((e) => e.widget)
          .firstWhere(
              (w) => (w as Image).image.toString().contains('rocket-orange'));
      final at = t.getTopLeft(find.byWidget(rocket));
      await t.pump(const Duration(seconds: 3));
      expect(t.getTopLeft(find.byWidget(rocket)), at);
    });
  });

  testWidgets('reduce motion: the tank fills at once', (t) async {
    await t.pumpWidget(const MediaQuery(
      data: MediaQueryData(disableAnimations: true),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(height: 300, child: FuelTank(fuel: 4)),
      ),
    ));
    final tween = t.widget<TweenAnimationBuilder<double>>(
        find.byType(TweenAnimationBuilder<double>));
    expect(tween.duration, Duration.zero);
  });

  test('fuel screens use colour tokens only', () {
    for (final f in [
      'lib/features/game/fuel/fuel_launch.dart',
      'lib/features/game/fuel/fuel_item.dart',
      'lib/features/game/fuel/fuel_screen.dart',
    ]) {
      final src = File(f).readAsStringSync();
      expect(src.contains('Color(0x'), isFalse, reason: f);
      expect(RegExp(r'(?<![A-Za-z])Colors\.').hasMatch(src), isFalse, reason: f);
    }
  });
}
