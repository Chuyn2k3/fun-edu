import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/billing/unlock_store.dart';
import 'package:funedu/ui/widgets/pressable.dart';
import 'package:funedu/data/app_database.dart';
import 'package:funedu/profile/kid_repository.dart';
import 'package:funedu/features/subject/writing_map_screen.dart';
import 'package:funedu/features/trace/trace_pad.dart';
import 'package:funedu/progress/progress_repository.dart';
import 'package:funedu/stroke/geometry.dart';
import 'package:funedu/stroke/glyph.dart';
import 'package:funedu/stroke/glyph_repository.dart';
import 'package:go_router/go_router.dart';

import 'package:funedu/learning/writing_ladder.dart';

void _setSize(WidgetTester t, double w, double h) {
  t.view.physicalSize = Size(w, h);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

final _stroke = Stroke([Point2(0.1, 0.5), Point2(0.9, 0.5)]);

const _labels = {'net-ngang': 'Nét ngang', 'net-xien': 'Nét xiên'};

Future<AppDatabase> _pump(
  WidgetTester t, {
  bool master = false,
  List<String> traced = const [],
  ProgressRepository Function(AppDatabase)? repo,
}) async {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  if (master) {
    await t.runAsync(
      () => ProgressRepository(db, kidId: 1)
          .recordGlyphCompleted('net-ngang', failedStrokes: 0),
    );
  }
  for (final id in traced) {
    await t.runAsync(
      () => ProgressRepository(db, kidId: 1)
          .recordGlyphCompleted(id, failedStrokes: 0),
    );
  }
  final router = GoRouter(
    initialLocation: '/subject/viet',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => const Scaffold(body: Text('home stub')),
      ),
      GoRoute(
        path: '/subject/viet',
        builder: (_, __) => const WritingMapScreen(),
      ),
      GoRoute(
        path: '/dictation',
        builder: (_, __) => const Scaffold(body: Text('dictation stub')),
      ),
      GoRoute(
        path: '/dictation/tieng',
        builder: (_, __) => const Scaffold(body: Text('syllable stub')),
      ),
      GoRoute(
        path: '/practice/:glyphId',
        builder: (_, s) => PracticeScreen(s.pathParameters['glyphId']!),
      ),
    ],
  );
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        // Feature tests run on an unlocked app (billing has its own tests).
        isUnlockedProvider.overrideWithValue(true),
        unlockKnownProvider.overrideWithValue(true),
        databaseProvider.overrideWithValue(db),
        currentKidIdProvider.overrideWith((ref) async => 1),
        if (repo != null)
          progressRepositoryProvider.overrideWith((ref) async => repo(db)),
        glyphListProvider.overrideWith(
          (ref) async => [
            for (final id in writingLadder)
              Glyph(id: id, label: _labels[id] ?? id, strokes: [_stroke]),
          ],
        ),
        glyphProvider.overrideWith(
          (ref, id) async => Glyph(
            id: id,
            label: _labels[id] ?? id,
            strokes: [_stroke],
          ),
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await t.pumpAndSettle();
  return db;
}

class _FailingRepo extends ProgressRepository {
  _FailingRepo(super.db) : super(kidId: 1);

  @override
  Future<void> recordGlyphCompleted(
    String glyphId, {
    required int failedStrokes,
  }) async =>
      throw StateError('disk full');
}

/// Tiles sharing the topmost tile's y.
int _firstRowCount(WidgetTester t) {
  final tops = [
    for (final e in find.byType(Pressable).evaluate())
      t.getTopLeft(find.byWidget(e.widget)).dy,
  ];
  final first = tops.reduce((a, b) => a < b ? a : b);
  return tops.where((y) => (y - first).abs() < 1).length;
}

void main() {
  testWidgets('"Nghe – viết chữ" shows from 3 traced digits or letters',
      (t) async {
    _setSize(t, 375, 667);
    await _pump(t, traced: ['so-1', 'chu-a', 'net-xien']);
    expect(find.text('Nghe – viết chữ'), findsNothing);
    expect(find.text('Nghe – viết tiếng'), findsNothing);
  });

  testWidgets('"Nghe – viết tiếng" shows from 3 writable syllables', (t) async {
    _setSize(t, 375, 667);
    await _pump(t, traced: ['chu-b', 'chu-c', 'chu-l', 'chu-a', 'dau-sac']);
    expect(find.text('Nghe – viết chữ'), findsOneWidget);
    expect(find.text('Nghe – viết tiếng'), findsOneWidget);
    expect(
      t
          .getSize(find.ancestor(
              of: find.text('Nghe – viết tiếng'),
              matching: find.byType(Pressable)))
          .height,
      greaterThanOrEqualTo(64),
    );
    await t.tap(find.text('Nghe – viết tiếng'));
    await t.pumpAndSettle();
    expect(find.text('syllable stub'), findsOneWidget);
  });

  testWidgets('"Nghe – viết" opens the dictation round', (t) async {
    _setSize(t, 375, 667);
    await _pump(t, traced: ['so-1', 'chu-a', 'hoa-a']);
    expect(find.text('Nghe – viết chữ'), findsOneWidget);
    expect(find.text('Nghe – viết tiếng'), findsNothing);
    expect(
      t
          .getSize(find.ancestor(
              of: find.text('Nghe – viết chữ'),
              matching: find.byType(Pressable)))
          .height,
      greaterThanOrEqualTo(64),
    );
    await t.tap(find.text('Nghe – viết chữ'));
    await t.pumpAndSettle();
    expect(find.text('dictation stub'), findsOneWidget);
  });

  testWidgets('mastered glyph shows a tick, others do not', (t) async {
    _setSize(t, 375, 667);
    await _pump(t, master: true);
    final ngang = find.ancestor(
      of: find.text('Nét ngang'),
      matching: find.byType(Pressable),
    );
    final xien = find.ancestor(
      of: find.text('Nét xiên'),
      matching: find.byType(Pressable),
    );
    expect(
      find.descendant(
          of: ngang, matching: find.byKey(const ValueKey('mastered'))),
      findsOneWidget,
    );
    expect(
      find.descendant(
          of: xien, matching: find.byKey(const ValueKey('mastered'))),
      findsNothing,
    );
  });

  testWidgets('tapping a glyph opens its practice screen', (t) async {
    _setSize(t, 375, 667);
    await _pump(t);
    await t.tap(find.text('Nét xiên'));
    await t.pumpAndSettle();
    expect(find.text('Viết Nét xiên'), findsOneWidget);
  });

  testWidgets('finishing a practice records the glyph, returns, shows tick',
      (t) async {
    _setSize(t, 375, 667);
    final db = await _pump(t);
    await t.tap(find.text('Nét xiên'));
    await t.pumpAndSettle();

    final o = t.getTopLeft(find.byType(TracePad));
    final side = t.getSize(find.byType(TracePad)).width;
    await t.runAsync(() async {
      await t.dragFrom(
          o + Offset(0.1 * side, 0.5 * side), Offset(0.8 * side, 0));
      await Future<void>.delayed(const Duration(milliseconds: 1400));
    });
    for (var i = 0; i < 6; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();
    }
    await t.pumpAndSettle();

    expect(find.text('Viết Nét xiên'), findsNothing);
    final xien = find.ancestor(
      of: find.text('Nét xiên'),
      matching: find.byType(Pressable),
    );
    expect(
      find.descendant(
          of: xien, matching: find.byKey(const ValueKey('mastered'))),
      findsOneWidget,
    );
    final lessons =
        await t.runAsync(() => db.select(db.lessonCompletions).get());
    expect(lessons, isEmpty);
  });

  for (final size in [const Size(375, 667), const Size(1024, 1366)]) {
    testWidgets('writing map has no overflow at $size', (t) async {
      _setSize(t, size.width, size.height);
      await _pump(t, master: true);
      expect(t.takeException(), isNull);
    });
  }

  for (final size in [const Size(390, 844), const Size(1366, 1024)]) {
    testWidgets('map shows four section headings and all tiles at $size',
        (t) async {
      _setSize(t, size.width, size.height);
      await _pump(t);
      final titles = ['Nét cơ bản', 'Chữ số', 'Chữ cái', 'Dấu thanh'];
      final seen = <String>{};
      final headingY = <String, double>{};
      final list = find.byType(Scrollable).first;
      void collect() {
        for (final w in t.widgetList<Text>(find.byType(Text))) {
          final d = w.data ?? '';
          if (d.startsWith('chu-') ||
              d.startsWith('dau-') ||
              d.startsWith('so-') ||
              d.startsWith('net-')) {
            seen.add(d);
          }
        }
        final offset = t.state<ScrollableState>(list).position.pixels;
        for (final title in titles) {
          final f = find.text(title);
          if (f.evaluate().isNotEmpty) {
            headingY[title] = t.getTopLeft(f).dy + offset;
          }
        }
      }

      collect();
      for (var i = 0; i < 40; i++) {
        await t.drag(list, const Offset(0, -300));
        await t.pump();
        collect();
      }
      expect(headingY.keys, containsAll(titles));
      final ys = [for (final title in titles) headingY[title]!];
      expect(ys, orderedEquals([...ys]..sort()));
      expect(seen.where((d) => d.startsWith('chu-')), hasLength(29));
      expect(seen.where((d) => d.startsWith('dau-')), hasLength(5));
      expect(seen.where((d) => d.startsWith('so-')), hasLength(10));
      // net-ngang / net-xien have display labels in this harness: 3 + 44.
      expect(seen, hasLength(47));
    });
  }

  testWidgets('tapping a letter tile opens its practice screen', (t) async {
    _setSize(t, 390, 844);
    await _pump(t);
    await t.scrollUntilVisible(find.text('chu-aw'), 300);
    await t.pumpAndSettle();
    await t.tap(find.text('chu-aw'));
    await t.pumpAndSettle();
    expect(find.text('Viết chu-aw'), findsOneWidget);
  });

  testWidgets('no overflow at text scale 1.3 on tablet with headings',
      (t) async {
    _setSize(t, 1366, 1024);
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(t, master: true);
    expect(t.takeException(), isNull);
    await t.scrollUntilVisible(find.text('Dấu thanh'), 300);
    expect(find.text('Dấu thanh'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('double tap on a tile opens only one practice screen', (t) async {
    _setSize(t, 375, 667);
    await _pump(t);
    await t.tap(find.text('Nét xiên'));
    await t.tap(find.text('Nét xiên'));
    await t.pumpAndSettle();
    expect(find.byType(PracticeScreen, skipOffstage: false), findsOneWidget);
  });

  testWidgets('map back button is at least 64 pt', (t) async {
    _setSize(t, 375, 667);
    await _pump(t);
    final size = t.getSize(find.ancestor(
      of: find.byIcon(Icons.chevron_left_rounded),
      matching: find.byType(InkResponse),
    ));
    expect(size.width, greaterThanOrEqualTo(64));
    expect(size.height, greaterThanOrEqualTo(64));
  });

  testWidgets('a failed save shows a snackbar and still returns', (t) async {
    _setSize(t, 375, 667);
    await _pump(t, repo: _FailingRepo.new);
    await t.tap(find.text('Nét xiên'));
    await t.pumpAndSettle();
    final o = t.getTopLeft(find.byType(TracePad));
    final side = t.getSize(find.byType(TracePad)).width;
    await t.runAsync(() async {
      await t.dragFrom(
          o + Offset(0.1 * side, 0.5 * side), Offset(0.8 * side, 0));
      await Future<void>.delayed(const Duration(milliseconds: 1400));
    });
    for (var i = 0; i < 6; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();
    }
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Viết Nét xiên'), findsNothing);
    expect(find.text('Không lưu được kết quả'), findsOneWidget);
  });

  for (final (size, cols) in [
    (const Size(1366, 1024), 5),
    (const Size(1024, 1366), 4),
    (const Size(390, 844), 3),
  ]) {
    testWidgets('grid has $cols columns at $size', (t) async {
      _setSize(t, size.width, size.height);
      await _pump(t);
      expect(_firstRowCount(t), cols);
      if (size.shortestSide >= 600) {
        expect(t.getSize(find.byType(Pressable).first).width,
            greaterThanOrEqualTo(120));
      }
      expect(t.takeException(), isNull);
    });
  }
}
