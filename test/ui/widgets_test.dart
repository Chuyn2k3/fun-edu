import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/features/dev/gallery_screen.dart';
import 'package:funedu/features/writing/ruled_paper.dart';
import 'package:funedu/stroke/geometry.dart';
import 'package:funedu/stroke/glyph.dart';
import 'package:funedu/ui/theme/app_theme.dart';
import 'package:funedu/ui/theme/contrast.dart';
import 'package:funedu/ui/theme/tokens.dart';
import 'package:funedu/ui/widgets/dotted_background.dart';
import 'package:funedu/ui/widgets/floating_nav_bar.dart';
import 'package:funedu/ui/widgets/nav_rail.dart';
import 'package:funedu/ui/widgets/primary_button.dart';
import 'package:funedu/ui/widgets/progress_ring.dart';
import 'package:flutter/material.dart';

Widget host(Widget child) => MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  testWidgets('DottedBackground wraps its painter in a RepaintBoundary',
      (tester) async {
    await tester.pumpWidget(host(const DottedBackground(child: Text('x'))));
    final boundary = find.descendant(
      of: find.byType(DottedBackground),
      matching: find.byType(RepaintBoundary),
    );
    expect(boundary, findsAtLeastNWidgets(1));
    final paints = tester
        .widgetList<CustomPaint>(find.descendant(
          of: find.byType(DottedBackground),
          matching: find.byType(CustomPaint),
        ))
        .where((c) => c.painter != null);
    expect(paints, isNotEmpty);
    for (final c in paints) {
      expect(c.isComplex, isTrue);
      expect(c.willChange, isFalse);
    }
  });

  testWidgets('PrimaryButton is at least 64 tall and fires onPressed',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(
        host(PrimaryButton(label: 'Bắt đầu', onPressed: () => taps++)));
    expect(tester.getSize(find.byType(PrimaryButton)).height,
        greaterThanOrEqualTo(64));
    await tester.tap(find.text('Bắt đầu'));
    expect(taps, 1);
  });

  testWidgets('disabled PrimaryButton ignores taps', (tester) async {
    await tester.pumpWidget(
        host(const PrimaryButton(label: 'Bắt đầu', onPressed: null)));
    await tester.tap(find.text('Bắt đầu'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(PrimaryButton)).height,
        greaterThanOrEqualTo(64));
  });

  testWidgets('ProgressRing shows done/total, total 0 is safe', (tester) async {
    await tester.pumpWidget(
        host(const ProgressRing(done: 6, total: 14, color: Colors.blue)));
    expect(find.text('6/14'), findsOneWidget);
    await tester.pumpWidget(
        host(const ProgressRing(done: 0, total: 0, color: Colors.blue)));
    expect(find.text('0/0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('FloatingNavBar reports tapped index', (tester) async {
    int? picked;
    await tester.pumpWidget(host(FloatingNavBar(
      items: const [
        NavItem(icon: Icons.edit, label: 'Học'),
        NavItem(icon: Icons.star, label: 'Chơi'),
      ],
      selected: 0,
      onSelect: (i) => picked = i,
    )));
    await tester.tap(find.text('Chơi'));
    expect(picked, 1);
  });

  testWidgets('NavRail shows every item at least 80x80 and reports index',
      (tester) async {
    int? picked;
    await tester.pumpWidget(host(NavRail(
      items: const [
        NavItem(icon: Icons.edit, label: 'Học'),
        NavItem(icon: Icons.star, label: 'Chơi'),
        NavItem(icon: Icons.home, label: 'Nhà'),
      ],
      selected: 0,
      onSelect: (i) => picked = i,
    )));
    for (final label in ['Học', 'Chơi', 'Nhà']) {
      final size = tester.getSize(find
          .ancestor(of: find.text(label), matching: find.byType(InkWell))
          .first);
      expect(size.width, greaterThanOrEqualTo(80));
      expect(size.height, greaterThanOrEqualTo(80));
    }
    await tester.tap(find.text('Chơi'));
    expect(picked, 1);
  });

  testWidgets('NavRail selected label meets 4.5:1 on its pill', (tester) async {
    await tester.pumpWidget(host(NavRail(
      items: const [
        NavItem(icon: Icons.edit, label: 'Học'),
        NavItem(icon: Icons.star, label: 'Chơi'),
      ],
      selected: 0,
      onSelect: (_) {},
    )));
    final label = tester.widget<Text>(find.text('Học'));
    final pill = tester
        .widgetList<Container>(find.ancestor(
            of: find.text('Học'), matching: find.byType(Container)))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .firstWhere((d) => d.color != null)
        .color!;
    // The pill is translucent over the white rail.
    final fill = Color.alphaBlend(pill, AppColors.card);
    expect(contrastRatio(label.style!.color!, fill), greaterThanOrEqualTo(4.5));
  });

  testWidgets('GalleryScreen shows the NavRail on a tablet', (tester) async {
    tester.view.physicalSize = const Size(1024, 1366);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const GalleryScreen()));
    expect(find.byType(NavRail), findsOneWidget);
    expect(find.byType(FloatingNavBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('GalleryScreen builds at 390x844 without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const GalleryScreen()));
    expect(tester.takeException(), isNull);
    expect(find.byType(GalleryScreen), findsOneWidget);
  });
  group('RuledPaper', () {
    test('grid columns match the five-line row gap, centred', () {
      final xs = RuledPaper.gridColumns(const Size(500, 500));
      expect(xs, isNotEmpty);
      for (var i = 1; i < xs.length; i++) {
        expect(xs[i] - xs[i - 1], closeTo(100, 1e-6));
      }
      expect(xs.first, closeTo(50, 1e-6));
    });

    test('grid is off by default', () {
      expect(const RuledPaper().grid, isFalse);
      expect(const RuledPaper(grid: true).grid, isTrue);
    });

    // chu-b's ruling in window coordinates: 7 o li tall, baseline 6 down.
    const windowed = GlyphRuling(
      cell: 1 / 7,
      baseline: 6 / 7,
      windowX: 0,
      windowY: 0,
      windowSide: 1,
    );

    Future<void> pumpPaper(WidgetTester t, RuledPaper paper) =>
        t.pumpWidget(host(SizedBox(width: 350, height: 350, child: paper)));

    test('horizontal lines: one per o li, closed grid, baseline included', () {
      final ys = RuledPaper.horizontalLines(windowed);
      expect(ys, hasLength(7 + 1));
      expect(ys.first, closeTo(0, 1e-9));
      expect(ys.last, closeTo(1, 1e-9));
      expect(ys.any((y) => (y - 6 / 7).abs() < 1e-9), isTrue);
      for (var i = 1; i < ys.length; i++) {
        expect(ys[i] - ys[i - 1], closeTo(1 / 7, 1e-9));
      }
    });

    test('heavy lines are the baseline and the x-height line', () {
      final heavy = RuledPaper.heavyLines(windowed);
      expect(heavy, hasLength(2));
      expect(heavy[0], closeTo(4 / 7, 1e-9));
      expect(heavy[1], closeTo(6 / 7, 1e-9));
    });

    test('lines in frame units are mapped into the window', () {
      // chu-a: frame cell 1/12, window 5 o li from row 5, baseline row 8.
      const frame = GlyphRuling(
        cell: 1 / 12,
        baseline: 8 / 12,
        windowX: 4 / 12,
        windowY: 5 / 12,
        windowSide: 5 / 12,
      );
      final ys = RuledPaper.horizontalLines(frame);
      expect(ys, hasLength(6));
      expect(ys.any((y) => (y - 3 / 5).abs() < 1e-9), isTrue);
      expect(RuledPaper.verticalLines(frame), hasLength(6));
      expect(RuledPaper.heavyLines(frame)[0], closeTo(1 / 5, 1e-9));
    });

    test('a half-ô-li window centres its vertical lines', () {
      // Zoomed tone mark: 2.5 o li square, left edge between two columns.
      const mark = GlyphRuling(
        cell: 1 / 12,
        baseline: 8 / 12,
        windowX: 4.5 / 12,
        windowY: 4 / 12,
        windowSide: 2.5 / 12,
      );
      final xs = RuledPaper.verticalLines(mark);
      expect(xs, hasLength(3));
      expect(xs.first, closeTo(0.1, 1e-9));
      expect(xs.last, closeTo(0.9, 1e-9));
      // Horizontal lines stay on the baseline grid.
      final ys = RuledPaper.horizontalLines(mark);
      expect(ys, hasLength(3));
      expect(ys.first, closeTo(0, 1e-9));
      expect(ys.last, closeTo(0.8, 1e-9));
    });

    testWidgets('the faint context letter is clipped to the pad', (t) async {
      await t.pumpWidget(host(const SizedBox(
        width: 200,
        height: 200,
        child: FaintLetter(strokes: [
          Stroke([Point2(0.5, 0.9), Point2(0.5, 1.6)]),
        ]),
      )));
      expect(find.byType(FaintLetter),
          paints..clipRect(rect: const Rect.fromLTWH(0, 0, 200, 200)));
    });

    testWidgets('without a ruling: the five exercise-book lines', (t) async {
      await pumpPaper(t, const RuledPaper());
      expect(find.byType(RuledPaper), paintsExactlyCountTimes(#drawLine, 5));
    });

    testWidgets('with a ruling: o li squares (horizontal + vertical lines)',
        (t) async {
      await pumpPaper(t, const RuledPaper(ruling: windowed));
      expect(
          find.byType(RuledPaper), paintsExactlyCountTimes(#drawLine, 8 + 8));
    });
  });
}
