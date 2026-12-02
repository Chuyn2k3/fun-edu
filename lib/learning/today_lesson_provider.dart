import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../billing/free_tier.dart';
import '../progress/level_repository.dart';
import '../progress/progress_repository.dart';
import '../stroke/glyph_repository.dart';
import 'lesson_composer.dart';
import 'lesson_item.dart';
import 'writing_ladder.dart';

/// Today's lesson items (writing and math), based on bundled glyphs and the
/// child's progress and placed levels.
final todayLessonProvider = FutureProvider<List<LessonItem>>((ref) async {
  final available = await ref.watch(glyphRepositoryProvider).listIds();
  final stats =
      await (await ref.watch(progressRepositoryProvider.future)).glyphStats();
  final levels = await ref.watch(levelRepositoryProvider.future);
  final writingStart = await levels.effectiveLevelOf('viet');
  final mathLevel = await levels.effectiveLevelOf('toan');
  final vietnameseLevel = await levels.effectiveLevelOf('tieng-viet');
  return composeTodayLessonItems(
    ladder: writingLadder,
    stats: stats,
    // Without the unlock, only free glyphs (basic strokes, digits).
    available: {
      for (final id in available)
        if (levels.unlocked || isGlyphFree(id)) id,
    },
    writingStartIndex: writingStart,
    mathLevelIndex: mathLevel,
    vietnameseLevelIndex: vietnameseLevel,
  );
});
