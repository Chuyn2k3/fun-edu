import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../game/data/game_repository.dart';
import '../../../game/fuel/fuel_rules.dart';
import '../../../game/scene/rocket_sprite.dart';
import '../../../progress/progress_repository.dart';
import '../../../billing/unlock_store.dart';
import '../../../stroke/dictation_window.dart';
import '../../../stroke/glyph.dart';
import '../../../stroke/glyph_repository.dart';
import '../../../ui/feedback/feedback.dart';
import '../../../ui/theme/tokens.dart';
import '../../dictation/dictation_pick.dart';
import '../../dictation/dictation_screen.dart';
import 'fuel_item.dart';
import 'fuel_launch.dart';

/// "Nạp nhiên liệu": [fuelRoundSize] glyphs written from Chíp's voice fill
/// the rocket's tank; then the kid's rocket launches. Stars and the record
/// are written once, when the launch starts.
class FuelScreen extends ConsumerStatefulWidget {
  const FuelScreen({this.rng, super.key});

  final math.Random? rng;

  @override
  ConsumerState<FuelScreen> createState() => _FuelScreenState();
}

class _FuelScreenState extends ConsumerState<FuelScreen> {
  late final math.Random _rng = widget.rng ?? math.Random();
  Map<String, Glyph> _glyphs = const {};
  Map<DictationGroup, GlyphRuling?> _papers = const {};
  List<String> _eligible = const [];
  List<String> _round = const [];
  final Set<String> _missed = {};
  int _index = 0;
  double _fuel = 0;
  int _firstTries = 0;
  bool _loaded = false;
  ({String rocket, bool newRecord})? _launch;
  bool _recording = false;

  /// The glyph being written, null otherwise (for tests).
  @visibleForTesting
  String? get currentGlyphId =>
      _loaded && _launch == null && _index < _round.length
          ? _round[_index]
          : null;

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
      final byId = {for (final g in glyphs) g.id: g};
      setState(() {
        _glyphs = byId;
        _papers = {
          for (final group in DictationGroup.values)
            group: groupRuling([
              for (final g in glyphs)
                if (dictationGroupOf(g.id) == group) g,
            ]),
        };
        final eligible = [
          for (final id in eligibleDictationIds(stats,
              unlocked: ref.read(isUnlockedProvider)))
            if (byId.containsKey(id)) id,
        ];
        // Same gate as the hub card, also when the route is opened directly.
        _eligible =
            eligible.length >= dictationMinEligible ? eligible : const [];
        _loaded = true;
      });
      _newRound();
    } catch (e, st) {
      debugPrint('fuel load failed: $e\n$st');
      if (mounted) setState(() => _loaded = true);
    }
  }

  void _newRound() {
    setState(() {
      _round = pickFuelRound(_eligible, _rng, retry: Set.of(_missed));
      _missed.clear();
      _index = 0;
      _fuel = 0;
      _firstTries = 0;
      _launch = null;
      _recording = false;
    });
  }

  void _onDone(String id, double gained, bool firstTry) {
    if (gained == 0) _missed.add(id);
    setState(() {
      _fuel += gained;
      if (firstTry) _firstTries++;
      _index++;
    });
    if (_index >= _round.length) _finish();
  }

  Future<void> _finish() async {
    if (_recording) return;
    _recording = true;
    var rocket = RocketSprite.forItem('rocket_orange').asset;
    var newRecord = false;
    // Kept before the awaits: the child may leave while the round is saved,
    // and Góc Chơi must still refresh its stars and record.
    final revision = ref.read(gameDataRevisionProvider.notifier);
    try {
      final repo = await ref.read(gameRepositoryProvider.future);
      rocket = RocketSprite.forItem((await repo.selected()).rocket).asset;
      await repo.addCosmicStars(_firstTries);
      newRecord = await repo.recordFuelReach(fuelMilestoneFor(_fuel));
      revision.state++;
    } catch (e, st) {
      debugPrint('fuel record failed: $e\n$st');
      if (mounted) {
        showAppToast(context, 'Không lưu được kết quả',
            kind: AppToastKind.warning);
      }
    }
    if (!mounted) return;
    setState(() => _launch = (rocket: rocket, newRecord: newRecord));
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(backgroundColor: AppColors.background);
    }
    if (_round.isEmpty) {
      return const DictationEnd(line: 'Bé tô thêm chữ để mở nhé!');
    }
    final launch = _launch;
    if (launch != null) {
      return FuelLaunch(
        key: ValueKey('fuel-launch-${identityHashCode(launch)}'),
        rocketAsset: launch.rocket,
        fuel: _fuel,
        newRecord: launch.newRecord,
        // Once only: a second tap in the same frame would start another
        // round and lose the missed glyphs' priority.
        onAgain: () {
          if (_launch != null) _newRound();
        },
        onBack: () => Navigator.of(context).maybePop(),
      );
    }
    if (_index >= _round.length) {
      return const Scaffold(backgroundColor: AppColors.background);
    }
    final id = _round[_index];
    final glyph = _glyphs[id]!;
    return KeyedSubtree(
      key: ValueKey('fuel-$_index-$id'),
      child: FuelItem(
        glyph: glyph,
        group: _papers[dictationGroupOf(id)],
        step: _index + 1,
        fuel: _fuel,
        onDone: (gained, firstTry) => _onDone(id, gained, firstTry),
      ),
    );
  }
}
