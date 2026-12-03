import '../../progress/level_repository.dart';

/// The Toán level and writing start a game asks questions from: the levels
/// the kid plays (no higher than the free part without the lifetime unlock).
/// Every game (rocket race, Chíp du lịch) reads them here, so none can skip
/// the free tier.
Future<({int math, int writingStart})> playedRaceLevels(
        LevelRepository levels) async =>
    (
      math: await levels.effectiveLevelOf('toan'),
      writingStart: await levels.effectiveLevelOf('viet'),
    );
