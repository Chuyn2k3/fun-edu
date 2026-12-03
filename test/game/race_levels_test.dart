import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/data/app_database.dart';
import 'package:funedu/game/engine/race_levels.dart';
import 'package:funedu/learning/writing_ladder.dart';
import 'package:funedu/profile/kid_repository.dart';
import 'package:funedu/progress/level_repository.dart';

void main() {
  test('games play the levels a locked kid is allowed', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final kid = await KidRepository(db).addKid(nickname: 'Na', avatar: 'a', age: 5);
    await LevelRepository(db, kidId: kid).setLevel('toan', 9);
    await LevelRepository(db, kidId: kid).setLevel('viet', writingLadder.indexOf('chu-a'));
    final locked =
        await playedRaceLevels(LevelRepository(db, kidId: kid, unlocked: false));
    expect(locked.math, 2);
    expect(locked.writingStart, writingLadder.indexOf('so-9'));
    final open =
        await playedRaceLevels(LevelRepository(db, kidId: kid, unlocked: true));
    expect(open.math, 9);
    expect(open.writingStart, writingLadder.indexOf('chu-a'));
  });
}
