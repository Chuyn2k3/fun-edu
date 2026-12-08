// Store screenshots: real screens with sample data, framed with a Vietnamese
// line, at the sizes App Store Connect and Google Play ask for.
//
//   flutter test store_shots
//
// Output: build/store_shots/<device>/<n>-<name>.png (not committed).
// Not part of `flutter test` (only test/ runs there).
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/data/app_database.dart';
import 'package:funedu/explore/explore_flags.dart';
import 'package:funedu/explore/geography_level.dart';
import 'package:funedu/features/explore/geography_session_screen.dart';
import 'package:funedu/features/game/fuel/fuel_item.dart';
import 'package:funedu/features/home/home_screen.dart';
import 'package:funedu/features/writing/writing_screen.dart';
import 'package:funedu/growth/review_prompt.dart';
import 'package:funedu/learning/lesson_item.dart';
import 'package:funedu/learning/today_lesson_provider.dart';
import 'package:funedu/parent/screens/progress_tab.dart';
import 'package:funedu/profile/kid_repository.dart';
import 'package:funedu/progress/progress_repository.dart';
import 'package:funedu/screen_time/screen_time_service.dart';
import 'package:funedu/stroke/glyph.dart';
import 'package:funedu/stroke/glyph_repository.dart';
import 'package:funedu/ui/assets.dart';
import 'package:funedu/ui/theme/app_theme.dart';
import 'package:funedu/ui/theme/tokens.dart';
import 'package:funedu/voice/speaker.dart';
import 'package:go_router/go_router.dart';

class _Silent implements Speaker {
  @override
  Future<void> speak(String text) async {}
  @override
  Future<void> stop() async {}
}

typedef _Device = ({
  String name,
  int width,
  int height,
  double ratio,
  EdgeInsets safe,
});

const List<_Device> _devices = [
  (
    name: 'iphone-6.7',
    width: 1290,
    height: 2796,
    ratio: 3,
    safe: EdgeInsets.only(top: 59, bottom: 34),
  ),
  (
    name: 'iphone-6.5',
    width: 1242,
    height: 2688,
    ratio: 3,
    safe: EdgeInsets.only(top: 44, bottom: 34),
  ),
  (
    name: 'ipad-12.9',
    width: 2048,
    height: 2732,
    ratio: 2,
    safe: EdgeInsets.only(top: 24, bottom: 20),
  ),
  (
    name: 'android',
    width: 1080,
    height: 1920,
    ratio: 2.5,
    safe: EdgeInsets.only(top: 24),
  ),
];

Glyph _glyph(String id) =>
    Glyph.fromJson(jsonDecode(File('assets/glyphs/$id.json').readAsStringSync())
        as Map<String, dynamic>);

/// Shared sample data: one kid who has learned for a while.
Future<AppDatabase> _sampleDb() async {
  final db = AppDatabase(NativeDatabase.memory());
  final kids = KidRepository(db);
  final kid = await kids.addKid(nickname: 'Na', avatar: AppImages.chipMain, age: 5);
  final now = DateTime.now();
  await ScreenTimeService(db, kids, now: () => now)
      .addUsage(kid, const Duration(minutes: 12));
  for (var d = 0; d < 9; d++) {
    await db
        .into(db.lessonCompletions)
        .insert(LessonCompletionsCompanion.insert(
          kidId: kid,
          completedAt: now.subtract(Duration(days: d)),
          starsEarned: 3,
        ));
  }
  for (final id in [
    'net-ngang',
    'net-doc',
    'net-xien',
    'so-1',
    'so-2',
    'so-3',
    'chu-a',
    'chu-b',
    'chu-c',
    'chu-o',
  ]) {
    for (var i = 0; i < 3; i++) {
      await db.logAttempt(
          kidId: kid,
          glyphId: id,
          strokeIndex: 0,
          ok: true,
          error: null,
          deviation: 0,
          drawn: null);
    }
  }
  return db;
}

List<Override> _base(AppDatabase db) => [
      databaseProvider.overrideWithValue(db),
      speakerProvider.overrideWithValue(_Silent()),
      currentKidIdProvider.overrideWith((ref) async => 1),
      exploreIslandEnabledProvider.overrideWithValue(true),
    ];

typedef _Shot = ({String name, String line, Widget Function(AppDatabase) app});

final List<_Shot> _shots = [
  (
    name: '1-trang-chu',
    line: 'Bé tự học mỗi ngày\ncùng chim Chíp',
    app: (db) => ProviderScope(
          overrides: [
            ..._base(db),
            homeSummaryProvider.overrideWith((ref) async => const HomeSummary(
                  totalStars: 27,
                  learnedDaysThisWeek: 5,
                  masteredWriting: 10,
                  exploreDone: 6,
                  exploreTotal: 18,
                )),
            todayLessonProvider.overrideWith((ref) async =>
                const [WritingItem('chu-a'), MathItem(1), WritingItem('so-3')]),
          ],
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(),
            routerConfig: GoRouter(routes: [
              GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
            ]),
          ),
        ),
  ),
  (
    name: '2-tap-viet',
    line: 'Tập viết đúng nét,\nđúng ô li',
    app: (db) => ProviderScope(
          overrides: _base(db),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(),
            home: WritingScreen(
              glyph: _glyph('chu-a'),
              step: 2,
              totalSteps: 4,
              onCompleted: (_) {},
            ),
          ),
        ),
  ),
  (
    name: '3-nap-nhien-lieu',
    line: 'Viết đúng chữ,\ntên lửa bay cao!',
    app: (db) => ProviderScope(
          overrides: _base(db),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(),
            home: FuelItem(
              glyph: _glyph('so-4'),
              group: null,
              step: 5,
              fuel: 4,
              onDone: (_, __) {},
            ),
          ),
        ),
  ),
  (
    name: '4-kham-pha',
    line: 'Khám phá Việt Nam\nvà thế giới quanh em',
    app: (db) => ProviderScope(
          overrides: [
            ..._base(db),
            homeSummaryProvider.overrideWith((ref) async => const HomeSummary(
                totalStars: 27, learnedDaysThisWeek: 5, masteredWriting: 10)),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(),
            home: GeographySessionScreen(
              level: geographyLevels[1],
              random: Random(3),
              onCompleted: (_, __) {},
            ),
          ),
        ),
  ),
  (
    name: '5-ba-me',
    line: 'Ba mẹ xem bé\ntiến bộ từng ngày',
    app: (db) => ProviderScope(
          overrides: [
            ..._base(db),
            reviewDueProvider.overrideWith((ref, id) async => false),
            glyphListProvider.overrideWith((ref) async => [
                  for (final f
                      in (Directory('assets/glyphs').listSync()
                        ..sort((a, b) => a.path.compareTo(b.path))))
                    if (f.path.endsWith('.json'))
                      _glyph(f.uri.pathSegments.last.replaceAll('.json', '')),
                ]),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(),
            home: Scaffold(
              backgroundColor: AppColors.background,
              appBar: AppBar(
                  title: const Text('Góc ba mẹ'),
                  backgroundColor: AppColors.background),
              body: const ProgressTab(kidId: 1),
            ),
          ),
        ),
  ),
];

Future<void> _loadFonts() async {
  final nunito = FontLoader('Nunito');
  for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold', 'Black']) {
    nunito.addFont(rootBundle.load('assets/fonts/Nunito-$w.ttf'));
  }
  await nunito.load();
  final root = Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter';
  final icons = File(
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final bytes = icons.readAsBytesSync();
    await (FontLoader('MaterialIcons')
          ..addFont(Future.value(ByteData.view(bytes.buffer))))
        .load();
  }
}

/// The store frame: the line on top, the screen below in a rounded "device".
class _Frame extends StatelessWidget {
  const _Frame({required this.device, required this.line, required this.app});

  final _Device device;
  final String line;
  final Widget app;

  @override
  Widget build(BuildContext context) {
    final w = device.width / device.ratio;
    final h = device.height / device.ratio;
    final tablet = w >= 600;
    final screen = Size(w, h);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        width: w,
        height: h,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [GameColors.fuelGold, AppColors.background],
          ),
        ),
        child: Column(
          children: [
            SizedBox(height: h * 0.05),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: w * 0.06),
              child: Text(
                line,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontWeight: FontWeight.w900,
                  fontSize: tablet ? 64 : w * 0.085,
                  height: 1.15,
                  color: AppColors.text,
                ),
              ),
            ),
            SizedBox(height: h * 0.035),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: w * 0.07),
                child: FittedBox(
                  alignment: Alignment.topCenter,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(tablet ? 40 : 52),
                      border: Border.all(color: AppColors.text, width: 14),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(tablet ? 26 : 38),
                      child: SizedBox(
                        width: screen.width,
                        height: screen.height,
                        child: MediaQuery(
                          data: MediaQueryData(
                            size: screen,
                            devicePixelRatio: device.ratio,
                            padding: device.safe,
                            viewPadding: device.safe,
                          ),
                          child: app,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void main() {
  setUpAll(_loadFonts);

  for (final device in _devices) {
    for (final shot in _shots) {
      testWidgets('${device.name} ${shot.name}', (t) async {
        t.view.physicalSize =
            Size(device.width.toDouble(), device.height.toDouble());
        t.view.devicePixelRatio = device.ratio;
        addTearDown(t.view.reset);
        final db = (await t.runAsync(_sampleDb))!;
        addTearDown(db.close);
        final key = GlobalKey();
        await t.pumpWidget(RepaintBoundary(
          key: key,
          child: _Frame(device: device, line: shot.line, app: shot.app(db)),
        ));
        // Let data load, then decode every picture on screen.
        for (var i = 0; i < 4; i++) {
          await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 100)));
          await t.pump(const Duration(milliseconds: 300));
        }
        await t.runAsync(() async {
          for (final e in find.byType(Image).evaluate()) {
            await precacheImage((e.widget as Image).image, e);
          }
        });
        await t.pump(const Duration(seconds: 1));
        await t.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: device.ratio);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('build/store_shots/${device.name}/${shot.name}.png')
            ..createSync(recursive: true);
          file.writeAsBytesSync(png!.buffer.asUint8List());
          expect(image.width, device.width);
          expect(image.height, device.height);
        });
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 10));
      });
    }
  }
}
