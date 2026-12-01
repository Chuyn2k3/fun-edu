import 'dart:math' as math;

import '../../learning/writing_ladder.dart';
import '../../progress/progress_repository.dart';
import '../../stroke/dictation_window.dart';

/// Glyphs in one dictation round.
const dictationRoundSize = 5;

/// The "Nghe – viết" button shows from this many eligible glyphs.
const dictationMinEligible = 3;

/// Digits, letters and capitals the child has traced at least once, in
/// [ladder] order.
List<String> eligibleDictationIds(
  Map<String, GlyphStat> stats, {
  List<String> ladder = writingLadder,
}) =>
    [
      for (final id in ladder)
        if (dictationGroupOf(id) != null && (stats[id]?.completions ?? 0) >= 1)
          id,
    ];

/// Up to [dictationRoundSize] distinct ids: the [retry] ids still eligible
/// first (glyphs missed last round), then the others in random order.
List<String> pickDictationRound(
  List<String> eligible,
  math.Random rng, {
  Set<String> retry = const {},
}) {
  final first = [
    for (final id in eligible)
      if (retry.contains(id)) id,
  ]..shuffle(rng);
  final rest = [
    for (final id in eligible)
      if (!retry.contains(id)) id,
  ]..shuffle(rng);
  return [...first, ...rest].take(dictationRoundSize).toList();
}
