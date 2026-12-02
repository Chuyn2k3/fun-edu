import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/billing/free_tier.dart';
import 'package:funedu/billing/unlock_store.dart';
import 'package:funedu/data/app_database.dart';
import 'package:funedu/explore/explore_island.dart';
import 'package:funedu/learning/writing_ladder.dart';
import 'package:funedu/profile/kid_repository.dart';

void main() {
  test('free glyphs: basic strokes and digits only', () {
    for (final id in ['net-xien', 'net-ngang', 'so-0', 'so-9']) {
      expect(isGlyphFree(id), isTrue, reason: id);
    }
    for (final id in ['chu-a', 'hoa-a', 'dau-sac']) {
      expect(isGlyphFree(id), isFalse, reason: id);
    }
  });

  test('free levels', () {
    for (final s in ['toan', 'tieng-viet', 'tieng-anh']) {
      expect(isLevelFree(s, 0), isTrue);
      expect(isLevelFree(s, 2), isTrue);
      expect(isLevelFree(s, 3), isFalse);
    }
    final first = exploreIslands.first.id;
    expect(isLevelFree(first, 1), isTrue);
    expect(isLevelFree(first, 2), isFalse);
    expect(isLevelFree(exploreIslands[1].id, 0), isFalse);
    expect(isLevelFree('viet', writingLadder.indexOf('so-9')), isTrue);
    expect(isLevelFree('viet', writingLadder.indexOf('chu-a')), isFalse);
  });

  test('the level played while locked', () {
    expect(effectiveLevel('toan', 7, unlocked: false), 2);
    expect(effectiveLevel('toan', 1, unlocked: false), 1);
    expect(effectiveLevel('toan', 7, unlocked: true), 7);
    expect(
        effectiveLevel('viet', writingLadder.indexOf('chu-a'), unlocked: false),
        writingLadder.indexOf('so-9'));
    expect(effectiveLevel(exploreIslands.first.id, 5, unlocked: false), 1);
    expect(lastFreeLevel(exploreIslands[1].id), -1);
  });

  group('UnlockStore', () {
    late AppDatabase db;
    late UnlockStore store;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      store = UnlockStore(db);
    });
    tearDown(() => db.close());

    test('sources are added and removed', () async {
      expect((await store.read()).unlocked, isFalse);
      await store.add(UnlockSource.store);
      await store.add(UnlockSource.family);
      expect((await store.read()).sources,
          {UnlockSource.store, UnlockSource.family});
      await store.remove(UnlockSource.family);
      final s = await store.read();
      expect(s.sources, {UnlockSource.store});
      expect(s.unlocked, isTrue);
    });

    test('pending purchases are kept by purchase key', () async {
      await store.addPending({'purchaseKey': 'k1', 'platform': 'ios'});
      await store.addPending({'purchaseKey': 'k2', 'platform': 'android'});
      await store.addPending({'purchaseKey': 'k1', 'platform': 'ios'});
      expect(
          (await store.pending()).map((p) => p['purchaseKey']), ['k1', 'k2']);
      await store.clearPending('k1');
      expect((await store.pending()).map((p) => p['purchaseKey']), ['k2']);
    });

    test('wiping kid data or all data keeps the unlock', () async {
      await store.add(UnlockSource.store);
      await store.addPending({'purchaseKey': 'k1'});
      final kids = KidRepository(db);
      await kids.wipeKidData();
      expect((await store.read()).unlocked, isTrue);
      expect(await store.pending(), hasLength(1));
      await kids.deleteAllData();
      expect((await store.read()).unlocked, isTrue);
      expect(await store.pending(), hasLength(1));
    });
  });
}
