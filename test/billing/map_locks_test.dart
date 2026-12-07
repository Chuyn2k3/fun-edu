import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/billing/locked.dart';
import 'package:funedu/billing/unlock_store.dart';
import 'package:funedu/data/app_database.dart';
import 'package:funedu/explore/geography_level.dart';
import 'package:funedu/features/explore/explore_hub_screen.dart';
import 'package:funedu/features/subject/geography_map_screen.dart';
import 'package:funedu/features/subject/math_map_screen.dart';
import 'package:funedu/features/subject/writing_map_screen.dart';
import 'package:funedu/learning/writing_ladder.dart';
import 'package:funedu/math/math_level.dart';
import 'package:funedu/profile/kid_repository.dart';
import 'package:funedu/progress/level_repository.dart';
import 'package:funedu/stroke/geometry.dart';
import 'package:funedu/stroke/glyph.dart';
import 'package:funedu/stroke/glyph_repository.dart';
import 'package:funedu/voice/speaker.dart';
import 'package:go_router/go_router.dart';

import '../voice/fake_speaker.dart';

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 3; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await t.pump();
  }
  await t.pumpAndSettle();
}

Future<(FakeSpeaker, List<String>)> _pump(WidgetTester t, Widget screen,
    {bool? unlocked}) async {
  t.view.physicalSize = const Size(390, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  await t.runAsync(() async {
    await LevelRepository(db, kidId: 1).setLevel('toan', 7);
    await LevelRepository(db, kidId: 1).setLevel('dia-ly', 2);
  });
  final speaker = FakeSpeaker();
  final visited = <String>[];
  final router = GoRouter(
    initialLocation: '/map',
    routes: [
      GoRoute(path: '/', builder: (_, __) => const Scaffold()),
      GoRoute(path: '/map', builder: (_, __) => screen),
      GoRoute(
        path: '/:a/:b',
        builder: (_, s) {
          visited.add(s.uri.path);
          return const Scaffold(body: Text('opened'));
        },
      ),
    ],
  );
  addTearDown(router.dispose);
  await t.pumpWidget(ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      currentKidIdProvider.overrideWith((ref) async => 1),
      if (unlocked != null) unlockKnownProvider.overrideWithValue(unlocked),
      speakerProvider.overrideWithValue(speaker),
      glyphListProvider.overrideWith((ref) async => [
            for (final id in writingLadder)
              Glyph(id: id, label: id, strokes: [
                Stroke([const Point2(0.1, 0.5), const Point2(0.9, 0.5)])
              ]),
          ]),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await _settle(t);
  return (speaker, visited);
}

void main() {
  testWidgets('locked Toán: level 4 is locked and Chíp says why', (t) async {
    final (speaker, visited) =
        await _pump(t, const MathMapScreen(), unlocked: false);
    expect(find.byKey(const ValueKey('paid-lock-3')), findsOneWidget);
    expect(find.byKey(const ValueKey('paid-lock-1')), findsNothing);
    await t.tap(find.text(mathLevels[3].title));
    await t.pumpAndSettle();
    expect(speaker.spoken.last, lockedLine);
    expect(visited, isEmpty);
    final faded = find.ancestor(
      of: find.text(mathLevels[3].title),
      matching: find.byWidgetPredicate((w) => w is Opacity && w.opacity < 1),
    );
    expect(faded, findsNothing);
  });

  testWidgets('unlocked Toán: no paid locks', (t) async {
    await _pump(t, const MathMapScreen(), unlocked: true);
    expect(find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('paid-lock')),
        findsNothing);
  });

  testWidgets('locked Viết: letters are locked, digits are not', (t) async {
    final (speaker, visited) =
        await _pump(t, const WritingMapScreen(), unlocked: false);
    expect(find.byKey(const ValueKey('paid-lock-chu-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('paid-lock-so-1')), findsNothing);
    await t.ensureVisible(find.text('chu-a'));
    await t.tap(find.text('chu-a'));
    await t.pumpAndSettle();
    expect(speaker.spoken.last, lockedLine);
    expect(visited, isEmpty);
  });

  testWidgets(
      'temporary free mode: Địa lý level 3 and Sinh học open with no purchase',
      (t) async {
    expect(kBillingLockEnabled, isFalse);
    final (_, visitedGeo) = await _pump(t, const GeographyMapScreen());
    expect(
        find.byWidgetPredicate((w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('paid-lock')),
        findsNothing);
    await t.tap(find.text(geographyLevels[2].title));
    await t.pumpAndSettle();
    expect(visitedGeo, ['/practice-dia-ly/2']);

    final (_, visitedHub) = await _pump(t, const ExploreHubScreen());
    await t.ensureVisible(find.byKey(const ValueKey('island-sinh-hoc')));
    await t.tap(find.byKey(const ValueKey('island-sinh-hoc')));
    await t.pumpAndSettle();
    expect(visitedHub, ['/subject/sinh-hoc']);
  });

  test('billingLockEnabledProvider false forces unlockKnownProvider to true',
      () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final c = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(db),
    ]);
    addTearDown(c.dispose);
    await c.read(unlockProvider.future);
    expect(c.read(billingLockEnabledProvider), isFalse);
    expect(c.read(unlockKnownProvider), isTrue);
    expect(c.read(isUnlockedProvider), isTrue);

    final lockedContainer = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(db),
      billingLockEnabledProvider.overrideWithValue(true),
    ]);
    addTearDown(lockedContainer.dispose);
    await lockedContainer.read(unlockProvider.future);
    expect(lockedContainer.read(unlockKnownProvider), isFalse);
    expect(lockedContainer.read(isUnlockedProvider), isFalse);
  });
}
