import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../collection/notebook.dart';
import '../../collection/notebook_pages.dart';
import '../../data/app_database.dart';
import '../../profile/kid_repository.dart';
import '../../progress/progress_repository.dart';
import '../../billing/unlock_store.dart';
import '../../stroke/dictation.dart';
import '../../stroke/dictation_window.dart';
import '../../stroke/glyph.dart';
import '../../stroke/glyph_repository.dart';
import '../../ui/assets.dart';
import '../../ui/feedback/feedback.dart';
import '../../ui/layout/form_factor.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/speech_bubble.dart';
import '../../voice/speaker.dart';
import 'dictation_item.dart';
import 'dictation_pick.dart';

/// "Nghe – viết": a round of up to five glyphs the child has traced, written
/// from Chíp's voice without a model. Right glyphs go into "Vở của bé".
class DictationScreen extends ConsumerStatefulWidget {
  const DictationScreen({this.rng, super.key});

  final math.Random? rng;

  @override
  ConsumerState<DictationScreen> createState() => _DictationScreenState();
}

class _DictationScreenState extends ConsumerState<DictationScreen> {
  late final math.Random _rng = widget.rng ?? math.Random();
  Map<String, Glyph> _glyphs = const {};
  Map<DictationGroup, GlyphRuling?> _papers = const {};
  List<String> _eligible = const [];
  List<String> _round = const [];
  int _index = 0;
  final Set<String> _missed = {};
  int _right = 0;
  bool _loaded = false;

  /// The glyph being written, null on the end screen (for tests).
  @visibleForTesting
  String? get currentGlyphId =>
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
      final byId = {for (final g in glyphs) g.id: g};
      final papers = <DictationGroup, GlyphRuling?>{
        for (final group in DictationGroup.values)
          group: groupRuling([
            for (final g in glyphs)
              if (dictationGroupOf(g.id) == group) g,
          ]),
      };
      setState(() {
        _glyphs = byId;
        _papers = papers;
        _eligible = [
          for (final id in eligibleDictationIds(stats,
              unlocked: ref.read(isUnlockedProvider)))
            if (byId.containsKey(id)) id,
        ];
        _loaded = true;
      });
      _newRound();
    } catch (e, st) {
      debugPrint('dictation load failed: $e\n$st');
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

  Future<void> _log(
      String glyphId, List<(int, bool, String?, double, Stroke?)> rows,
      {int? strokeCount}) async {
    final db = ref.read(databaseProvider);
    try {
      final kidId = await ref.read(currentKidIdProvider.future);
      if (kidId == null) return;
      for (final r in rows) {
        await db.logAttempt(
          kidId: kidId,
          glyphId: glyphId,
          strokeIndex: r.$1,
          ok: r.$2,
          error: r.$3,
          deviation: r.$4,
          drawn: r.$5,
        );
      }
      if (strokeCount != null) {
        await refreshNotebookPage(db, kidId, glyphId, strokeCount: strokeCount);
        if (mounted) ref.invalidate(notebookProvider);
      }
    } catch (e, st) {
      debugPrint('dictation log failed: $e\n$st');
      if (mounted) {
        showAppToast(context, 'Không lưu được kết quả',
            kind: AppToastKind.warning);
      }
    }
  }

  /// One wrong row at stroke 0 per wrong "Xong": "Vở của bé" (bestWritings)
  /// then counts it as one mistake of the next right writing, whichever
  /// stroke was wrong.
  void _onWrong(Glyph glyph, DictationResult r) {
    final n = glyph.strokes.length;
    final index = math.min(r.firstWrong ?? 0, n - 1);
    final dev = index < r.perStroke.length ? r.perStroke[index].deviation : 0.0;
    unawaited(_log(glyph.id, [(0, false, r.error?.name, dev, null)]));
  }

  void _onDone(Glyph glyph, DictationItemOutcome outcome) {
    if (outcome.correct) {
      _right++;
      unawaited(_log(
        glyph.id,
        [
          for (var i = 0; i < outcome.glyphStrokes.length; i++)
            (i, true, null, 0.0, outcome.glyphStrokes[i]),
        ],
        strokeCount: glyph.strokes.length,
      ));
    } else {
      _missed.add(glyph.id);
    }
    setState(() => _index++);
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(backgroundColor: AppColors.background);
    }
    if (_round.isEmpty) {
      return _end('Bé tô thêm vài chữ rồi mình chơi Nghe – viết nhé!',
          again: false);
    }
    if (_index >= _round.length) {
      return _end('Bé viết đúng $_right/${_round.length} chữ!', again: true);
    }
    final glyph = _glyphs[_round[_index]]!;
    return KeyedSubtree(
      key: ValueKey('dictation-$_index-${glyph.id}'),
      child: DictationItem(
        glyph: glyph,
        group: _papers[dictationGroupOf(glyph.id)],
        step: _index + 1,
        totalSteps: _round.length,
        onWrong: (r) => _onWrong(glyph, r),
        onDone: (o) => _onDone(glyph, o),
      ),
    );
  }

  Widget _end(String line, {required bool again}) =>
      DictationEnd(line: line, onAgain: again ? _newRound : null);
}

/// The end of a dictation round: Chíp's line, "Chơi tiếp" (when [onAgain] is
/// set) and "Về bản đồ".
class DictationEnd extends StatelessWidget {
  const DictationEnd({required this.line, this.onAgain, super.key});

  final String line;
  final VoidCallback? onAgain;

  @override
  Widget build(BuildContext context) {
    final tablet = context.isTablet;
    final button = tablet ? TabletSizes.kidTarget : 64.0;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Image.asset(AppImages.chipThumb,
                      height: tablet ? 240 : 180, fit: BoxFit.contain),
                  const SizedBox(height: 16),
                  _EndLine(line),
                  const SizedBox(height: 24),
                  if (onAgain != null) ...[
                    DictationButton(
                      label: 'Chơi tiếp',
                      onTap: onAgain,
                      height: button,
                      primary: true,
                    ),
                    const SizedBox(height: 14),
                  ],
                  DictationButton(
                    label: 'Về bản đồ',
                    onTap: () => Navigator.of(context).maybePop(),
                    height: button,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Chíp's last line, read aloud once.
class _EndLine extends ConsumerStatefulWidget {
  const _EndLine(this.text);

  final String text;

  @override
  ConsumerState<_EndLine> createState() => _EndLineState();
}

class _EndLineState extends ConsumerState<_EndLine> {
  late final Speaker _speaker = ref.read(speakerProvider);

  @override
  void initState() {
    super.initState();
    _speaker.speak(widget.text);
  }

  @override
  void dispose() {
    _speaker.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SpeechBubble(text: widget.text);
}
