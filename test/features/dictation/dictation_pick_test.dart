import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/features/dictation/dictation_pick.dart';
import 'package:funedu/progress/progress_repository.dart';

const _done = GlyphStat(completions: 1, cleanCompletions: 0);
const _never = GlyphStat(completions: 0, cleanCompletions: 0);

void main() {
  test('only traced digits, letters and capitals are eligible, in ladder order',
      () {
    final ids = eligibleDictationIds(
      {
        'hoa-a': _done,
        'chu-b': _done,
        'so-3': _done,
        'net-xien': _done,
        'dau-sac': _done,
        'chu-c': _never,
      },
      ladder: const ['net-xien', 'so-3', 'chu-c', 'chu-b', 'dau-sac', 'hoa-a'],
    );
    expect(ids, ['so-3', 'chu-b', 'hoa-a']);
  });

  test('a round has min(5, eligible) distinct eligible ids', () {
    final eligible = [
      'so-1',
      'so-2',
      'so-3',
      'chu-a',
      'chu-b',
      'chu-c',
      'hoa-a'
    ];
    for (var seed = 0; seed < 20; seed++) {
      final round = pickDictationRound(eligible, math.Random(seed));
      expect(round, hasLength(dictationRoundSize));
      expect(round.toSet(), hasLength(dictationRoundSize));
      expect(eligible, containsAll(round));
    }
  });

  test('ids to retry come first', () {
    final eligible = [
      'so-1',
      'so-2',
      'so-3',
      'chu-a',
      'chu-b',
      'chu-c',
      'hoa-a'
    ];
    for (var seed = 0; seed < 20; seed++) {
      final round = pickDictationRound(eligible, math.Random(seed),
          retry: {'chu-b', 'so-3'});
      expect(round.take(2).toSet(), {'chu-b', 'so-3'});
    }
  });

  test(
      '3 eligible ids make a round of 3; retry ids no longer eligible are dropped',
      () {
    final round = pickDictationRound(['so-1', 'chu-a', 'hoa-a'], math.Random(1),
        retry: {'chu-z'});
    expect(round.toSet(), {'so-1', 'chu-a', 'hoa-a'});
    expect(dictationMinEligible, 3);
  });

  test('a syllable is eligible when every letter and its mark were traced', () {
    final stats = {
      for (final id in ['chu-c', 'chu-a', 'dau-sac', 'chu-b', 'chu-g'])
        id: _done,
    };
    final words = eligibleSyllables(stats, syllables: const [
      ('cá', 'x'), // c, a, sắc: yes
      ('ba', 'x'), // b, a: yes
      ('gà', 'x'), // huyền not traced: no
      ('cô', 'x'), // ô not traced: no
    ]);
    expect(words, ['cá', 'ba']);
  });
}
