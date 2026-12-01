import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../stroke/dictation.dart';
import '../../stroke/dictation_window.dart';
import '../../stroke/glyph.dart';
import '../../stroke/glyph_session.dart';
import '../../stroke/grader.dart';
import '../../ui/assets.dart';
import '../../ui/layout/form_factor.dart';
import '../../ui/theme/depth.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/app_card.dart';
import '../../ui/widgets/pressable.dart';
import '../../ui/widgets/session_header.dart';
import '../../ui/widgets/speech_bubble.dart';
import '../../voice/speaker.dart';
import '../../voice/speech_wait.dart';
import '../trace/trace_pad.dart';
import '../writing/ruled_paper.dart';

const _contentMaxWidth = 560.0;
const _moveOnDelay = Duration(milliseconds: 1200);
const _flashDuration = Duration(milliseconds: 1500);
const _flashCount = 3;
const _cardPadding = 12.0;
const _missesBeforeModel = 3;

/// What Chíp says for a dictation mistake; [index] is the 0-based stroke.
String dictationMessage(
  DictationError error, {
  required int index,
  required int strokeCount,
}) =>
    switch (error) {
      DictationError.missingStroke =>
        'Chữ này còn thiếu nét. Bé xem nét số ${index + 1} nhé!',
      DictationError.extraStroke =>
        'Chữ này chỉ có $strokeCount nét thôi. Bé viết lại nhé!',
      DictationError.wrongSize => 'Bé viết vừa trong ô li nhé!',
      DictationError.wrongOrder =>
        'Nét số ${index + 1} phải viết trước cơ. Bé xem nhé!',
      DictationError.wrongDirection =>
        'Nét số ${index + 1} bé viết ngược chiều rồi. Bé xem nhé!',
      DictationError.tooShort ||
      DictationError.offPath =>
        'Nét số ${index + 1} chưa giống. Bé xem Chíp viết nhé!',
    };

/// How one dictated glyph ended.
class DictationItemOutcome {
  const DictationItemOutcome({
    required this.correct,
    this.glyphStrokes = const [],
    this.lastWrong,
  });

  /// Written right from dictation (not after tracing the model).
  final bool correct;

  /// The child's strokes in `glyph.inWindow()` coordinates (where tracing
  /// logs its strokes); empty when not [correct].
  final List<Stroke> glyphStrokes;
  final DictationResult? lastWrong;
}

/// One glyph of a "Nghe – viết" round: Chíp names it, the child writes it
/// on the ô li without a model and taps "Xong" to have it graded.
class DictationItem extends ConsumerStatefulWidget {
  const DictationItem({
    required this.glyph,
    required this.group,
    required this.step,
    required this.totalSteps,
    required this.onWrong,
    required this.onDone,
    super.key,
  });

  /// The glyph as loaded (frame coordinates).
  final Glyph glyph;

  /// The paper of the glyph's dictation group; null for digits.
  final GlyphRuling? group;
  final int step;
  final int totalSteps;

  /// Called for every "Xong" that was not right.
  final void Function(DictationResult wrong) onWrong;

  /// Called once when the glyph is over.
  final void Function(DictationItemOutcome outcome) onDone;

  @override
  ConsumerState<DictationItem> createState() => _DictationItemState();
}

class _DictationItemState extends ConsumerState<DictationItem>
    with SingleTickerProviderStateMixin {
  /// The model on the group paper: grading, flashes and tracing use it.
  late final Glyph _model = glyphInGroup(widget.glyph, widget.group);
  late final GradeConfig _config = dictationConfig(widget.glyph, widget.group);
  late final GradeConfig _barConfig =
      dictationConfig(widget.glyph, widget.group, bar: true);
  late final AnimationController _flash;
  late final Speaker _speaker = ref.read(speakerProvider);

  final List<Stroke> _ink = [];
  bool _faded = false;
  int _misses = 0;
  GlyphSession? _tracing;
  Stroke? _flashStroke;
  bool _over = false;
  SpeechWait? _wait;
  DictationResult? _lastWrong;

  String _chip = AppImages.chipMain;
  late String _message = _prompt;

  String get _prompt => 'Bé viết ${widget.glyph.spokenName} nhé!';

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

  /// Shows and says [message]; resolves after it was said (at least
  /// [atLeast]) unless the screen went away.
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
          _flashStroke = _model.strokes[tracing.currentIndex];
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
    widget.onDone(DictationItemOutcome(correct: false, lastWrong: _lastWrong));
  }

  Future<void> _check() async {
    if (_over || _ink.isEmpty || _faded || _tracing != null) return;
    final result = gradeDictation(_model, List.of(_ink), _config,
        barConfig: _barConfig, isBar: isShortBar);
    if (result.ok) {
      _over = true;
      final strokes = [
        for (final s in result.aligned)
          groupToGlyphWindow(s, widget.glyph, widget.group),
      ];
      if (!await _say('Đúng rồi! Bé viết ${widget.glyph.spokenName} đẹp lắm!',
          AppImages.chipThumb,
          atLeast: _moveOnDelay)) {
        return;
      }
      widget.onDone(DictationItemOutcome(correct: true, glyphStrokes: strokes));
      return;
    }
    _misses++;
    _lastWrong = result;
    widget.onWrong(result);
    if (_misses >= _missesBeforeModel) {
      setState(() {
        _ink.clear();
        _faded = false;
        _tracing = GlyphSession(_model);
      });
      await _say('Bé tô lại chữ mẫu nhé!', AppImages.chipEncourage);
      return;
    }
    final n = _model.strokes.length;
    final index = math.min(result.firstWrong ?? 0, n - 1);
    setState(() => _faded = true);
    if (!await _say(
        dictationMessage(result.error!,
            index: result.firstWrong ?? 0, strokeCount: n),
        AppImages.chipEncourage)) {
      return;
    }
    // The child may have started again while Chíp spoke: no flash over it.
    if (_tracing != null || _over || !_faded) return;
    setState(() => _flashStroke = _model.strokes[index]);
    _flash.forward(from: 0);
  }

  void _listen() => _speaker.speak(_prompt);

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
      title: 'Nghe – viết',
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

  Widget _paperCard() {
    final tracing = _tracing;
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
                  Positioned.fill(child: RuledPaper(ruling: _model.ruling)),
                  if (_flashStroke != null)
                    Positioned.fill(
                      key: const ValueKey('dictation-flash'),
                      child: IgnorePointer(
                        child: AnimatedBuilder(
                          animation: _flash,
                          builder: (_, __) => CustomPaint(
                            painter: DictationFlashPainter(
                                [_flashStroke!], _flash.value),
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
                        guide: tracing == null ? const [] : _model.strokes,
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

/// A kid button of the dictation screen; disabled when [onTap] is null.
class DictationButton extends StatelessWidget {
  const DictationButton({
    required this.label,
    required this.onTap,
    this.height = 64,
    this.primary = false,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final double height;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final filled = primary && enabled;
    return Semantics(
      button: true,
      enabled: enabled,
      child: Pressable(
        onTap: onTap ?? () {},
        builder: (pressed) => Container(
          height: height,
          alignment: Alignment.center,
          decoration: raisedDecoration(
            accent: filled ? AppColors.accent : Subject.viet.color,
            tint: filled ? AppColors.accent : Subject.viet.tint,
            radius: AppRadii.tile,
            pressed: pressed && enabled,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: filled
                      ? AppColors.card
                      : enabled
                          ? AppColors.text
                          : AppColors.textMuted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pulses model [strokes] in orange, three times over the animation.
class DictationFlashPainter extends CustomPainter {
  DictationFlashPainter(this.strokes, this.t);

  final List<Stroke> strokes;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final side = size.shortestSide;
    final pulse = math.sin(t * _flashCount * math.pi).abs();
    final color = AppColors.accent.withOpacity(pulse);
    for (final stroke in strokes) {
      if (stroke.points.isEmpty) continue;
      if (stroke.points.length == 1) {
        final p = stroke.points.single;
        canvas.drawCircle(Offset(p.x * side, p.y * side), side * 0.035,
            Paint()..color = color);
        continue;
      }
      final path = Path();
      for (var i = 0; i < stroke.points.length; i++) {
        final p = stroke.points[i];
        i == 0
            ? path.moveTo(p.x * side, p.y * side)
            : path.lineTo(p.x * side, p.y * side);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = side * 0.05,
      );
    }
  }

  @override
  bool shouldRepaint(DictationFlashPainter oldDelegate) =>
      oldDelegate.t != t || !listEquals(oldDelegate.strokes, strokes);
}
