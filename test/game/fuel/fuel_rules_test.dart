import 'dart:math' as math;

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/data/app_database.dart';
import 'package:funedu/game/data/game_repository.dart';
import 'package:funedu/game/fuel/fuel_rules.dart';
import 'package:funedu/profile/kid_repository.dart';

void main() {
  test('milestones by fuel', () {
    final expected = <double, FuelMilestone>{
      0.0: FuelMilestone.none,
      1.5: FuelMilestone.none,
      2.0: FuelMilestone.clouds,
      3.5: FuelMilestone.clouds,
      4.0: FuelMilestone.moon,
      6.0: FuelMilestone.mars,
      7.5: FuelMilestone.mars,
      8.0: FuelMilestone.saturn,
    };
    expected.forEach((f, m) => expect(fuelMilestoneFor(f), m, reason: '$f'));
    expect(fuelMilestoneName(FuelMilestone.moon), 'Mặt Trăng');
    expect(fuelMilestoneName(FuelMilestone.saturn), 'Sao Thổ');
  });

  test('fuel per letter: 1, then 1/2, then 0', () {
    expect(fuelFor(misses: 0, correct: true), 1);
    expect(fuelFor(misses: 1, correct: true), 0.5);
    expect(fuelFor(misses: 2, correct: false), 0);
    expect(fuelFor(misses: 0, correct: false), 0);
  });

  test('a round of 8 from 3 letters: no equal neighbours, retry first', () {
    for (var seed = 0; seed < 20; seed++) {
      final r = pickFuelRound(['so-1', 'chu-a', 'hoa-a'], math.Random(seed),
          retry: {'chu-a'});
      expect(r, hasLength(fuelRoundSize));
      expect(r.first, 'chu-a');
      for (var i = 1; i < r.length; i++) {
        expect(r[i], isNot(r[i - 1]));
      }
      expect(r.every(['so-1', 'chu-a', 'hoa-a'].contains), isTrue);
    }
  });

  test('a round from 10 letters has 8 different ones', () {
    final ten = [for (var i = 0; i < 10; i++) 'so-$i'];
    expect(pickFuelRound(ten, math.Random(1)).toSet(), hasLength(8));
  });

  group('repository', () {
    late AppDatabase db;
    late GameRepository repo;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      final kid =
          await KidRepository(db).addKid(nickname: 'Na', avatar: 'a', age: 5);
      repo = GameRepository(db, kidId: kid);
    });
    tearDown(() => db.close());

    test('addCosmicStars adds n stars, nothing for 0', () async {
      final before = await repo.totalStars();
      expect(await repo.addCosmicStars(3), before + 3);
      expect(await repo.totalStars(), before + 3);
      await repo.addCosmicStars(0);
      expect(await repo.totalStars(), before + 3);
    });

    test('the best milestone only goes up and stays on the device', () async {
      expect(await repo.fuelBest(), FuelMilestone.none);
      expect(await repo.recordFuelReach(FuelMilestone.moon), isTrue);
      expect(await repo.fuelBest(), FuelMilestone.moon);
      expect(await repo.recordFuelReach(FuelMilestone.clouds), isFalse);
      expect(await repo.recordFuelReach(FuelMilestone.moon), isFalse);
      expect(await repo.fuelBest(), FuelMilestone.moon);
      expect(await db.select(db.gameCounters).get(), isEmpty);
    });
  });
}
