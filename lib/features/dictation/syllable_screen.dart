import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../progress/progress_repository.dart';
import '../../billing/unlock_store.dart';
import '../../stroke/glyph.dart';
import '../../stroke/glyph_repository.dart';
import '../../stroke/syllable.dart';
import '../../ui/theme/tokens.dart';
import '../../vietnamese/vietnamese_generator.dart';
import 'dictation_pick.dart';
import 'dictation_screen.dart';
import 'syllable_item.dart';

/// "Nghe – viết tiếng": a round of up to five syllables whose letters and
/// tone marks the child has traced, written from Chíp's voice without a
/// model. Nothing is stored.
class SyllableDictationScreen extends ConsumerStatefulWidget {
  const SyllableDictationScreen({this.rng, super.key});

  final math.Random? rng;

  @override
  ConsumerState<SyllableDictationScreen> createState() =>
      _SyllableDictationScreenState();
}

class _SyllableDictationScreenState
    extends ConsumerState<SyllableDictationScreen> {
  late final math.Random _rng = widget.rng ?? math.Random();
  Map<String, SyllableModel> _models = const {};
  List<String> _eligible = const [];
  List<String> _round = const [];
  int _index = 0;
  final Set<String> _missed = {};
  int _right = 0;
  bool _loaded = false;

  /// The word being written, null on the end screen (for tests).
  @visibleForTesting
  String? get currentWord =>
      _loaded && _index < _round.length ? _round[_index] : null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final glyphs = await ref.read(glyphListProvider.future);
      final repo = await ref.read(progressRepositoryProvider.future);
      final stats = await repo.glyphStats();
      if (!mounted) return;
      final byId = <String, Glyph>{for (final g in glyphs) g.id: g};
      bool known(String w) {
        final p = parseSyllable(w);
        return p.letterIds.every(byId.containsKey) &&
            (p.markId == null || byId.containsKey(p.markId));
      }

      final words = [
        for (final (w, _) in dictationSyllables)
          if (known(w)) w,
      ];
      final paper = syllablePaperFor(words, byId);
      final spelling = {for (final (w, s) in dictationSyllables) w: s};
      setState(() {
        _models = {
          for (final w in words) w: buildSyllable(w, spelling[w]!, byId, paper),
        };
        _eligible = [
          for (final w in eligibleSyllables(stats,
              unlocked: ref.read(isUnlockedProvider)))
            if (_models.containsKey(w)) w,
        ];
        _loaded = true;
      });
      _newRound();
    } catch (e, st) {
      debugPrint('syllable dictation load failed: $e\n$st');
      if (mounted) setState(() => _loaded = true);
    }
  }

  void _newRound() {
    setState(() {
      _round = pickDictationRound(_eligible, _rng, retry: Set.of(_missed));
      _missed.clear();
      _index = 0;
      _right = 0;
    });
  }

  void _onDone(String word, SyllableItemOutcome outcome) {
    if (outcome.correct) {
      _right++;
    } else {
      _missed.add(word);
    }
    setState(() => _index++);
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(backgroundColor: AppColors.background);
    }
    if (_round.isEmpty) {
      return const DictationEnd(
          line: 'Bé tô thêm vài chữ rồi mình chơi Nghe – viết tiếng nhé!');
    }
    if (_index >= _round.length) {
      return DictationEnd(
        line: 'Bé viết đúng $_right/${_round.length} tiếng!',
        onAgain: _newRound,
      );
    }
    final word = _round[_index];
    return KeyedSubtree(
      key: ValueKey('syllable-$_index-$word'),
      child: SyllableItem(
        model: _models[word]!,
        step: _index + 1,
        totalSteps: _round.length,
        onWrong: (_) {},
        onDone: (o) => _onDone(word, o),
      ),
    );
  }
}
