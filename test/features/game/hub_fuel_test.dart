import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/data/app_database.dart';
import 'package:funedu/explore/explore_flags.dart';
import 'package:funedu/features/game/fuel/fuel_screen.dart';
import 'package:funedu/features/game/game_hub_screen.dart';
import 'package:funedu/game/data/game_repository.dart';
import 'package:funedu/game/fuel/fuel_rules.dart';
import 'package:funedu/progress/progress_repository.dart';
import 'package:funedu/router.dart';

import 'game_test_helpers.dart';

Future<void> _traced(AppDatabase db, int kid) async {
  final repo = ProgressRepository(db, kidId: kid);
  for (final id in ['so-1', 'chu-a', 'hoa-a']) {
    await repo.recordGlyphCompleted(id, failedStrokes: 0);
  }
}

Future<void> _openHub(WidgetTester t) async {
  appRouter.go('/game');
  await pumpReal(t, times: 8);
  expect(find.byType(GameHubScreen), findsOneWidget);
}

String _path() => appRouter.routerDelegate.currentConfiguration.uri.path;

const _card = ValueKey('hub-fuel');

void main() {
  testWidgets('locked until 3 glyphs are traced; a tap does not open it',
      (t) async {
    await bootGame(t);
    await _openHub(t);
    await t.ensureVisible(find.byKey(_card));
    expect(find.text('Bé tô thêm chữ để mở nhé!'), findsOneWidget);
    await t.tap(find.byKey(_card));
    await pumpReal(t, times: 4);
    expect(_path(), '/game');
  });

  testWidgets('open: no record yet, opens the game', (t) async {
    await bootGame(t, seed: _traced);
    await _openHub(t);
    await t.ensureVisible(find.byKey(_card));
    expect(find.text('Viết đúng để tên lửa bay cao!'), findsOneWidget);
    expect(find.text('Kỷ lục: chưa có'), findsOneWidget);
    expect(t.getSize(find.byKey(_card)).height, greaterThanOrEqualTo(64));
    await t.tap(find.byKey(_card));
    await pumpReal(t, times: 4);
    // Pushed over the hub, so its back button returns there.
    expect(find.byType(FuelScreen), findsOneWidget);
  });

  testWidgets('shows the record', (t) async {
    await bootGame(t, seed: (db, kid) async {
      await _traced(db, kid);
      await GameRepository(db, kidId: kid).recordFuelReach(FuelMilestone.moon);
    });
    await _openHub(t);
    await t.ensureVisible(find.byKey(_card));
    expect(find.text('Kỷ lục: Mặt Trăng'), findsOneWidget);
  });

  for (final on in [false, true]) {
    for (final size in const [
      Size(375, 667),
      Size(820, 1180),
      Size(1366, 1024),
    ]) {
      testWidgets(
          'lays out at $size with the explore switch ${on ? 'on' : 'off'}',
          (t) async {
        await bootGame(t,
            size: size,
            extra: [exploreIslandEnabledProvider.overrideWithValue(on)]);
        await _openHub(t);
        expect(t.takeException(), isNull);
        expect(find.byKey(_card), findsOneWidget);
      });
    }
  }

  for (final size in const [Size(1280, 870), Size(1366, 1024)]) {
    testWidgets('tablet landscape at $size keeps the race card tall',
        (t) async {
      await bootGame(t,
          size: size,
          extra: [exploreIslandEnabledProvider.overrideWithValue(true)]);
      await _openHub(t);
      expect(t.getSize(find.byKey(const ValueKey('hub-race-card'))).height,
          greaterThanOrEqualTo(280));
    });
  }

  testWidgets('the locked card keeps its words at full strength', (t) async {
    await bootGame(t);
    await _openHub(t);
    await t.ensureVisible(find.byKey(_card));
    final faded = find.ancestor(
      of: find.text('Bé tô thêm chữ để mở nhé!'),
      matching: find.byWidgetPredicate((w) => w is Opacity && w.opacity < 1),
    );
    expect(faded, findsNothing);
  });

  testWidgets('while the card loads it neither says locked nor speaks',
      (t) async {
    final never = Completer<({bool open, FuelMilestone best, String rocket})>();
    final h = await bootGame(t, extra: [
      fuelHubProvider.overrideWith((ref) => never.future),
    ]);
    await _openHub(t);
    await t.ensureVisible(find.byKey(_card));
    expect(find.text('Bé tô thêm chữ để mở nhé!'), findsNothing);
    h.speaker.spoken.clear();
    await t.tap(find.byKey(_card));
    await pumpReal(t, times: 2);
    expect(h.speaker.spoken, isNot(contains('Bé tô thêm chữ để mở nhé!')));
    expect(_path(), '/game');
  });
}
