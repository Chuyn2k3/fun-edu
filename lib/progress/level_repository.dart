import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../billing/free_tier.dart';
import '../billing/unlock_store.dart';
import '../data/app_database.dart';
import '../english/english_level.dart';
import '../explore/explore_flags.dart';
import '../explore/explore_island.dart';
import '../math/level_rule.dart';
import '../profile/kid_repository.dart';
import '../math/math_level.dart';
import '../vietnamese/vietnamese_level.dart';
import 'progress_repository.dart';

/// Placed levels of one kid. With a null [kidId] reads return null/false and
/// writes throw [StateError] (see [ProgressRepository]).
///
/// Without the lifetime unlock ([unlocked] false) the kid plays the
/// *effective* level (no higher than the last free one); the stored level is
/// never lowered by playing below it (spec 2026-12-02 §4).
class LevelRepository {
  LevelRepository(
    this._db, {
    required this.kidId,
    this.unlocked = true,
    Clock now = DateTime.now,
  }) : _now = now;

  final AppDatabase _db;
  final int? kidId;
  final bool unlocked;
  final Clock _now;

  /// The level the kid plays in [subject] (see [effectiveLevel]).
  Future<int> effectiveLevelOf(String subject) async =>
      effectiveLevel(subject, await levelOf(subject) ?? 0, unlocked: unlocked);

  /// Applies the level rule to [subject] and returns the level the kid now
  /// plays. Locked and stored above the last free level: unchanged (playing
  /// lower never pulls the stored level down). A locked level reached from
  /// the last free one is stored, but the returned (played) level stays.
  Future<int> _record(
    String subject, {
    required int firstTryCorrect,
    required int total,
    required int levelCount,
  }) =>
      _db.transaction(() async {
        final stored = (await levelOf(subject) ?? 0).clamp(0, levelCount - 1);
        if (!unlocked && stored > lastFreeLevel(subject)) {
          return effectiveLevel(subject, stored, unlocked: false);
        }
        final next = nextLevelIndex(
          current: stored,
          firstTryCorrect: firstTryCorrect,
          total: total,
          levelCount: levelCount,
        );
        await setLevel(subject, next);
        return effectiveLevel(subject, next, unlocked: unlocked);
      });

  Future<int?> levelOf(String subject) async {
    final kid = kidId;
    if (kid == null) return null;
    final row = await (_db.select(_db.subjectLevels)
          ..where((t) => t.kidId.equals(kid) & t.subject.equals(subject)))
        .getSingleOrNull();
    return row?.levelIndex;
  }

  Future<void> setLevel(String subject, int index) async {
    final kid = kidId ?? (throw StateError('No kid profile selected'));
    await _db.into(_db.subjectLevels).insertOnConflictUpdate(
          SubjectLevelsCompanion.insert(
            kidId: kid,
            subject: subject,
            levelIndex: index,
            placedAt: _now(),
          ),
        );
  }

  /// Forgets this kid's placement so they redo the placement test.
  Future<void> clearLevels() async {
    final kid = kidId ?? (throw StateError('No kid profile selected'));
    await (_db.delete(_db.subjectLevels)..where((t) => t.kidId.equals(kid)))
        .go();
  }

  /// True once both subjects have a stored level.
  Future<bool> isPlaced() async =>
      await levelOf('viet') != null && await levelOf('toan') != null;

  /// Applies the level rule to the math level and returns the level played.
  Future<int> recordMathSession({
    required int firstTryCorrect,
    required int total,
  }) =>
      _record('toan',
          firstTryCorrect: firstTryCorrect,
          total: total,
          levelCount: mathLevels.length);

  /// Applies the level rule to the Vietnamese level and returns the level
  /// played.
  Future<int> recordVietnameseSession({
    required int firstTryCorrect,
    required int total,
  }) =>
      _record('tieng-viet',
          firstTryCorrect: firstTryCorrect,
          total: total,
          levelCount: vietnameseLevels.length);

  /// Applies the level rule to the English level and returns the level
  /// played.
  Future<int> recordEnglishSession({
    required int firstTryCorrect,
    required int total,
  }) =>
      _record('tieng-anh',
          firstTryCorrect: firstTryCorrect,
          total: total,
          levelCount: englishLevels.length);

  /// Applies the level rule to [island]'s level and returns the level played.
  Future<int> recordExploreSession(
    ExploreIsland island, {
    required int firstTryCorrect,
    required int total,
  }) =>
      _record(island.id,
          firstTryCorrect: firstTryCorrect,
          total: total,
          levelCount: island.levels.length);

  /// Applies the level rule to the geography level and returns the new level.
  Future<int> recordGeographySession({
    required int firstTryCorrect,
    required int total,
  }) =>
      recordExploreSession(geographyIsland,
          firstTryCorrect: firstTryCorrect, total: total);
}

/// Async so callers never see a repository built before the current kid is
/// known; await `.future` instead of reading synchronously.
final levelRepositoryProvider = FutureProvider<LevelRepository>((ref) async {
  final kid = await ref.watch(currentKidIdProvider.future);
  return LevelRepository(ref.watch(databaseProvider),
      kidId: kid, unlocked: ref.watch(isUnlockedProvider));
});

final mathLevelIndexProvider = FutureProvider<int>((ref) async {
  final repo = await ref.watch(levelRepositoryProvider.future);
  return repo.effectiveLevelOf('toan');
});

final vietnameseLevelIndexProvider = FutureProvider<int>((ref) async {
  final repo = await ref.watch(levelRepositoryProvider.future);
  return repo.effectiveLevelOf('tieng-viet');
});

final englishLevelIndexProvider = FutureProvider<int>((ref) async {
  final repo = await ref.watch(levelRepositoryProvider.future);
  return repo.effectiveLevelOf('tieng-anh');
});

/// An island's level by island id, kept inside its ladder: a level synced
/// from a newer app version, or a bad value, never points past the end.
final exploreLevelIndexProvider =
    FutureProvider.family<int, String>((ref, id) async {
  final repo = await ref.watch(levelRepositoryProvider.future);
  final stored = await repo.effectiveLevelOf(id);
  var count = 1;
  for (final i in ref.watch(exploreIslandsProvider)) {
    if (i.id == id) count = i.levels.length;
  }
  return stored.clamp(0, count - 1);
});

final geographyLevelIndexProvider = FutureProvider<int>(
    (ref) => ref.watch(exploreLevelIndexProvider(geographyIsland.id).future));

final isPlacedProvider = FutureProvider<bool>((ref) async {
  final repo = await ref.watch(levelRepositoryProvider.future);
  return repo.isPlaced();
});
