import 'dart:math' as math;

import '../../billing/free_tier.dart';
import '../../learning/writing_ladder.dart';
import '../../progress/progress_repository.dart';
import '../../stroke/dictation_window.dart';
import '../../stroke/syllable.dart';
import '../../vietnamese/vietnamese_generator.dart';

/// Glyphs in one dictation round.
const dictationRoundSize = 5;

/// The "Nghe – viết" button shows from this many eligible glyphs.
const dictationMinEligible = 3;

/// Digits, letters and capitals the child has traced at least once, in
/// [ladder] order.
/// Without the lifetime unlock ([unlocked] false) only free glyphs.
List<String> eligibleDictationIds(
  Map<String, GlyphStat> stats, {
  List<String> ladder = writingLadder,
  bool unlocked = true,
}) =>
    [
      for (final id in ladder)
        if (dictationGroupOf(id) != null &&
            (stats[id]?.completions ?? 0) >= 1 &&
            (unlocked || isGlyphFree(id)))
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

/// Syllables of [syllables] whose letters and tone mark the child has all
/// traced at least once, in list order.
List<String> eligibleSyllables(
  Map<String, GlyphStat> stats, {
  List<(String, String)>? syllables,
  bool unlocked = true,
}) {
  bool traced(String id) =>
      (stats[id]?.completions ?? 0) >= 1 && (unlocked || isGlyphFree(id));
  return [
    for (final (word, _) in syllables ?? dictationSyllables)
      if (_allTraced(parseSyllable(word), traced)) word,
  ];
}

bool _allTraced(ParsedSyllable p, bool Function(String) traced) =>
    p.letterIds.every(traced) && (p.markId == null || traced(p.markId!));
