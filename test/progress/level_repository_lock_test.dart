import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/billing/unlock_store.dart';
import 'package:funedu/data/app_database.dart';
import 'package:funedu/features/dictation/dictation_pick.dart';
import 'package:funedu/learning/today_lesson_provider.dart';
import 'package:funedu/learning/lesson_item.dart';
import 'package:funedu/profile/kid_repository.dart';
import 'package:funedu/progress/level_repository.dart';
import 'package:funedu/progress/progress_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late int kid;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    kid = await KidRepository(db).addKid(nickname: 'Na', avatar: 'a', age: 5);
  });
  tearDown(() => db.close());

  LevelRepository repo({required bool unlocked}) =>
      LevelRepository(db, kidId: kid, unlocked: unlocked);

  test('locked: a kid placed at level 7 plays 2 and never drops below 7',
      () async {
    await repo(unlocked: true).setLevel('toan', 7);
    final r = repo(unlocked: false);
    expect(await r.effectiveLevelOf('toan'), 2);
    await r.recordMathSession(firstTryCorrect: 0, total: 5);
    expect(await r.levelOf('toan'), 7);
    expect(await r.effectiveLevelOf('toan'), 2);
  });

  test('locked: doing well at the last free level stores the next one quietly',
      () async {
    final r = repo(unlocked: false);
    await r.setLevel('toan', 2);
    final shown = await r.recordMathSession(firstTryCorrect: 5, total: 5);
    expect(await r.levelOf('toan'), 3);
    expect(shown, 2, reason: 'no level-up celebration onto a lock');
    expect(await repo(unlocked: true).effectiveLevelOf('toan'), 3);
  });

  test('unlocked: levels move as before', () async {
    final r = repo(unlocked: true);
    await r.setLevel('toan', 5);
    expect(await r.recordMathSession(firstTryCorrect: 5, total: 5), 6);
  });

  ProviderContainer container({required bool unlocked}) {
    final c = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(db),
      currentKidIdProvider.overrideWith((ref) async => kid),
      isUnlockedProvider.overrideWithValue(unlocked),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  test('the level providers give the level played', () async {
    await repo(unlocked: true).setLevel('toan', 7);
    expect(await container(unlocked: false).read(mathLevelIndexProvider.future), 2);
    expect(await container(unlocked: true).read(mathLevelIndexProvider.future), 7);
  });

  test('locked: today\'s lesson writes only basic strokes and digits', () async {
    // Placed past the digits, onto the letters.
    await repo(unlocked: true).setLevel('viet', 40);
    await repo(unlocked: true).setLevel('toan', 9);
    final items =
        await container(unlocked: false).read(todayLessonProvider.future);
    for (final i in items.whereType<WritingItem>()) {
      expect(i.glyphId.startsWith('net-') || i.glyphId.startsWith('so-'), isTrue,
          reason: i.glyphId);
    }
    for (final i in items.whereType<MathItem>()) {
      expect(i.levelIndex, lessThanOrEqualTo(2));
    }
  });

  test('locked: dictation offers only free glyphs; syllables none', () async {
    final progress = ProgressRepository(db, kidId: kid);
    for (final id in ['so-1', 'so-2', 'so-3', 'chu-c', 'chu-a', 'dau-sac', 'chu-b']) {
      await progress.recordGlyphCompleted(id, failedStrokes: 0);
    }
    final stats = await progress.glyphStats();
    expect(eligibleDictationIds(stats, unlocked: false), ['so-1', 'so-2', 'so-3']);
    expect(eligibleSyllables(stats, unlocked: false), isEmpty);
    expect(eligibleSyllables(stats), isNotEmpty);
  });
}
