import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../stroke/dictation_window.dart';
import '../../stroke/geometry.dart';
import '../../stroke/glyph.dart';
import '../../stroke/glyph_session.dart';
import '../../stroke/syllable.dart';
import '../../ui/assets.dart';
import '../../ui/layout/form_factor.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/app_card.dart';
import '../../ui/widgets/session_header.dart';
import '../../ui/widgets/speech_bubble.dart';
import '../../voice/speaker.dart';
import '../../voice/speech_wait.dart';
import '../trace/trace_pad.dart';
import '../writing/ruled_paper.dart';
import 'dictation_item.dart';

const _contentMaxWidth = 560.0;
const _moveOnDelay = Duration(milliseconds: 1200);
const _flashDuration = Duration(milliseconds: 1500);
const _cardPadding = 12.0;
const _missesBeforeModel = 3;

String _capitalised(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// What Chíp says for a syllable mistake.
String syllableMessage(SyllableResult r, SyllableModel m) {
  final mark = m.mark?.spokenName ?? '';
  final vowel =
      m.markOn == null ? '' : m.letters[m.markOn!].label.toLowerCase();
  final below = m.mark?.id == 'dau-nang';
  return switch (r.error!) {
    SyllableError.forgotMark => 'Bé quên $mark rồi!',
    SyllableError.missingStrokes => 'Tiếng này còn thiếu nét. Bé viết lại nhé!',
    SyllableError.extraStrokes => 'Tiếng này thừa nét rồi. Bé viết lại nhé!',
    SyllableError.wrongLetter =>
      '${_capitalised(m.letters[r.letterIndex!].spokenName)} chưa đúng. '
          'Bé xem Chíp viết nhé!',
    SyllableError.misplacedMark =>
      '${_capitalised(mark)} đặt ${below ? 'dưới' : 'trên'} $vowel nhé!',
    SyllableError.wrongMark =>
      '${_capitalised(mark)} chưa đúng. Bé xem Chíp viết nhé!',
  };
}

/// How one dictated syllable ended.
class SyllableItemOutcome {
  const SyllableItemOutcome({required this.correct});

  /// Written right from dictation (not after tracing the model).
  final bool correct;
}

({double x0, double x1, double y0, double y1}) _box(Iterable<Stroke> strokes) {
  var x0 = double.infinity, y0 = double.infinity;
  var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
  for (final s in strokes) {
    for (final p in s.points) {
      x0 = math.min(x0, p.x);
      x1 = math.max(x1, p.x);
      y0 = math.min(y0, p.y);
      y1 = math.max(y1, p.y);
    }
  }
  return (x0: x0, x1: x1, y0: y0, y1: y1);
}

/// [model] moved and scaled (one factor, 0.6–1.6) onto the box of [onto].
List<Stroke> _fitOnto(List<Stroke> model, List<Stroke> onto) {
  final m = _box(model), o = _box(onto);
  final sm = math.max(m.x1 - m.x0, m.y1 - m.y0);
  final so = math.max(o.x1 - o.x0, o.y1 - o.y0);
  final k = sm > 1e-6 && so > 1e-6 ? (so / sm).clamp(0.6, 1.6) : 1.0;
  final cmx = (m.x0 + m.x1) / 2, cmy = (m.y0 + m.y1) / 2;
  final cox = (o.x0 + o.x1) / 2, coy = (o.y0 + o.y1) / 2;
  return [
    for (final s in model)
      Stroke([
        for (final p in s.points)
          Point2((p.x - cmx) * k + cox, (p.y - cmy) * k + coy),
      ]),
  ];
}

/// One syllable of a "Nghe – viết tiếng" round: Chíp says it, the child
/// writes it on the ô li without a model and taps "Xong" to have it graded.
class SyllableItem extends ConsumerStatefulWidget {
  const SyllableItem({
    required this.model,
    required this.step,
    required this.totalSteps,
    required this.onWrong,
    required this.onDone,
    super.key,
  });

  final SyllableModel model;
  final int step;
  final int totalSteps;

  /// Called for every "Xong" that was not right.
  final void Function(SyllableResult wrong) onWrong;

  /// Called once when the syllable is over.
  final void Function(SyllableItemOutcome outcome) onDone;

  @override
  ConsumerState<SyllableItem> createState() => _SyllableItemState();
}

class _SyllableItemState extends ConsumerState<SyllableItem>
    with SingleTickerProviderStateMixin {
  SyllableModel get _m => widget.model;
  late final List<List<Stroke>> _letters = [
    for (final g in _m.letters) glyphInGroup(g, _m.paper).strokes,
  ];
  late final List<Stroke> _markStrokes =
      _m.mark == null ? const [] : glyphInGroup(_m.mark!, _m.paper).strokes;
  late final List<Stroke> _all = [
    for (final l in _letters) ...l,
    ..._markStrokes,
  ];
  late final GlyphRuling _paperLines = GlyphRuling(
    cell: _m.paper.cell / _m.paper.windowSide,
    baseline: (_m.paper.baseline - _m.paper.windowY) / _m.paper.windowSide,
    windowX: 0,
    windowY: 0,
    windowSide: 1,
  );
  late final AnimationController _flash;
  late final Speaker _speaker = ref.read(speakerProvider);

  final List<Stroke> _ink = [];
  bool _faded = false;
  int _misses = 0;
  GlyphSession? _tracing;
  List<Stroke>? _flashStrokes;
  bool _over = false;
  SpeechWait? _wait;

  String _chip = AppImages.chipMain;
  late String _message = _prompt;

  String get _prompt => 'Bé viết tiếng ${_m.word} nhé!';

  @override
  void initState() {
    super.initState();
    _flash = AnimationController(vsync: this, duration: _flashDuration);
    _speaker.speak(_message);
  }

  @override
  void dispose() {
    _wait?.cancel();
    _flash.dispose();
    _speaker.stop();
    super.dispose();
  }

  Future<bool> _say(String message, String chip,
      {Duration atLeast = Duration.zero}) async {
    setState(() {
      _message = message;
      _chip = chip;
    });
    _wait?.cancel();
    final wait = SpeechWait(_speaker.speak(message), atLeast: atLeast);
    _wait = wait;
    await wait.done;
    return mounted && identical(_wait, wait);
  }

  void _onStrokeEnd(Stroke drawn) {
    if (_over) return;
    final tracing = _tracing;
    if (tracing != null) {
      if (tracing.isComplete) return;
      final result = tracing.submit(drawn);
      setState(() {
        if (result.ok) {
          _ink.add(drawn);
          _flash.reset();
        } else if (!tracing.isComplete) {
          _flashStrokes = [_all[tracing.currentIndex]];
          _flash.forward(from: 0);
        }
      });
      if (tracing.isComplete) _finishTracing();
      return;
    }
    setState(() {
      if (_faded) {
        _ink.clear();
        _faded = false;
      }
      _flash.reset();
      _ink.add(drawn);
    });
  }

  Future<void> _finishTracing() async {
    _over = true;
    if (!await _say('Bé tô đẹp lắm!', AppImages.chipThumb,
        atLeast: _moveOnDelay)) {
      return;
    }
    widget.onDone(const SyllableItemOutcome(correct: false));
  }

  /// The model strokes to replay for [r], placed where the child wrote.
  List<Stroke>? _replayFor(SyllableResult r) {
    switch (r.error!) {
      case SyllableError.missingStrokes:
      case SyllableError.extraStrokes:
        return null;
      case SyllableError.wrongLetter:
        final i = r.letterIndex!;
        final drawn = i < r.letterStrokes.length ? r.letterStrokes[i] : null;
        return drawn == null || drawn.isEmpty
            ? _letters[i]
            : _fitOnto(_letters[i], drawn);
      case SyllableError.forgotMark:
      case SyllableError.misplacedMark:
      case SyllableError.wrongMark:
        final on = _m.markOn;
        if (on == null || _markStrokes.isEmpty) return null;
        if (on >= r.letterStrokes.length) return _markStrokes;
        final body = bodyStrokeCount(_m.letters[on]);
        final mine = _box(r.letterStrokes[on].take(body));
        final model = _box(_letters[on].take(body));
        final dx = (mine.x0 + mine.x1) / 2 - (model.x0 + model.x1) / 2;
        final dy =
            _m.mark!.id == 'dau-nang' ? mine.y1 - model.y1 : mine.y0 - model.y0;
        return [
          for (final s in _markStrokes)
            Stroke([for (final p in s.points) Point2(p.x + dx, p.y + dy)]),
        ];
    }
  }

  Future<void> _check() async {
    if (_over || _ink.isEmpty || _faded || _tracing != null) return;
    final result = gradeSyllable(_m, List.of(_ink));
    if (result.ok) {
      _over = true;
      if (!await _say(
          'Đúng rồi! Bé viết tiếng ${_m.word} đẹp lắm!', AppImages.chipThumb,
          atLeast: _moveOnDelay)) {
        return;
      }
      widget.onDone(const SyllableItemOutcome(correct: true));
      return;
    }
    _misses++;
    widget.onWrong(result);
    if (_misses >= _missesBeforeModel) {
      setState(() {
        _ink.clear();
        _faded = false;
        _tracing =
            GlyphSession(Glyph(id: _m.word, label: _m.word, strokes: _all));
      });
      await _say('Bé tô lại tiếng mẫu nhé!', AppImages.chipEncourage);
      return;
    }
    setState(() => _faded = true);
    if (!await _say(syllableMessage(result, _m), AppImages.chipEncourage)) {
      return;
    }
    // The child may have started again while Chíp spoke: no flash over it.
    if (_tracing != null || _over || !_faded) return;
    final replay = _replayFor(result);
    if (replay == null) return;
    setState(() => _flashStrokes = replay);
    _flash.forward(from: 0);
  }

  void _listen() => _speaker.speak('${_m.word}. ${_m.spelling}');

  void _clear() {
    if (_over) return;
    _flash.reset();
    setState(() {
      _ink.clear();
      _faded = false;
      _tracing?.reset();
    });
  }

  bool get _canCheck =>
      !_over && _tracing == null && _ink.isNotEmpty && !_faded;

  @override
  Widget build(BuildContext context) {
    final formFactor = context.formFactor;
    final header = SessionHeader(
      title: 'Nghe – viết tiếng',
      step: widget.step,
      totalSteps: widget.totalSteps,
      onBack: () => Navigator.of(context).maybePop(),
    );
    if (formFactor == FormFactor.phone) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _contentMaxWidth),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    header,
                    Expanded(child: _paperCard()),
                    const SizedBox(height: 8),
                    _chipLine(88),
                    const SizedBox(height: 8),
                    _buttons(64),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    final landscape = formFactor == FormFactor.tabletLandscape;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: TabletTextScale(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 8, 32, 24),
            child: Column(
              children: [
                header,
                const SizedBox(height: 12),
                Expanded(
                  child: landscape
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: _paperCard()),
                            const SizedBox(width: 32),
                            SizedBox(
                              width: 340,
                              child: Column(
                                children: [
                                  _chipLine(140),
                                  const SizedBox(height: 20),
                                  _buttons(TabletSizes.kidTarget,
                                      vertical: true),
                                ],
                              ),
                            ),
                          ],
                        )
                      : Column(
                          children: [
                            Expanded(child: _paperCard()),
                            const SizedBox(height: 20),
                            _chipLine(140),
                            const SizedBox(height: 14),
                            _buttons(TabletSizes.kidTarget),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _chipLine(double image) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Image.asset(_chip, width: image, height: image, fit: BoxFit.contain),
          const SizedBox(width: 8),
          Expanded(child: SpeechBubble(text: _message)),
        ],
      );

  Widget _buttons(double height, {bool vertical = false}) {
    final buttons = [
      DictationButton(label: 'Nghe lại', onTap: _listen, height: height),
      DictationButton(
          label: 'Xóa', onTap: _over ? null : _clear, height: height),
      DictationButton(
        label: 'Xong',
        onTap: _canCheck ? _check : null,
        height: height,
        primary: true,
      ),
    ];
    if (vertical) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, b) in buttons.indexed) ...[
            if (i > 0) const SizedBox(height: 14),
            b,
          ],
        ],
      );
    }
    return Row(
      children: [
        for (final (i, b) in buttons.indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: b),
        ],
      ],
    );
  }

  /// The writing band: 3 ô li above the x-height line to 3 below the
  /// baseline (window fractions).
  (double, double) get _band {
    final r = _paperLines;
    final top = r.baseline - 5 * r.cell;
    final bottom = r.baseline + 3 * r.cell;
    return (top.clamp(0.0, 1.0), bottom.clamp(0.0, 1.0));
  }

  Widget _paperCard() {
    final tracing = _tracing;
    final (bandTop, bandBottom) = _band;
    return AppCard(
      padding: const EdgeInsets.all(_cardPadding),
      child: LayoutBuilder(
        builder: (context, c) {
          final side = c.biggest.shortestSide;
          return Center(
            child: SizedBox(
              width: side,
              height: side,
              child: Stack(
                children: [
                  Positioned(
                    key: const ValueKey('syllable-band'),
                    left: 0,
                    right: 0,
                    top: bandTop * side,
                    height: (bandBottom - bandTop) * side,
                    child: ColoredBox(color: Subject.viet.tint),
                  ),
                  Positioned.fill(child: RuledPaper(ruling: _paperLines)),
                  if (_flashStrokes != null)
                    Positioned.fill(
                      key: const ValueKey('dictation-flash'),
                      child: IgnorePointer(
                        child: AnimatedBuilder(
                          animation: _flash,
                          builder: (_, __) => CustomPaint(
                            painter: DictationFlashPainter(
                                _flashStrokes!, _flash.value),
                          ),
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: Opacity(
                      opacity: _faded ? 0.35 : 1,
                      child: TracePad(
                        crayon: true,
                        onStrokeEnd: _onStrokeEnd,
                        guide: tracing == null ? const [] : _all,
                        inked: List.of(_ink),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
