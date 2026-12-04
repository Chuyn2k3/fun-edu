import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../game/fuel/fuel_rules.dart';
import '../../../stroke/dictation.dart';
import '../../../stroke/dictation_window.dart';
import '../../../stroke/glyph.dart';
import '../../../stroke/grader.dart';
import '../../../ui/assets.dart';
import '../../../ui/layout/form_factor.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/widgets/app_card.dart';
import '../../../ui/widgets/session_header.dart';
import '../../../ui/widgets/speech_bubble.dart';
import '../../../voice/speaker.dart';
import '../../../voice/speech_wait.dart';
import '../../dictation/dictation_item.dart';
import '../../trace/trace_pad.dart';
import '../../writing/ruled_paper.dart';
import 'glyph_model_card.dart';

const _contentMaxWidth = 600.0;
const _moveOnDelay = Duration(milliseconds: 1200);
const _flashDuration = Duration(milliseconds: 1500);
const _cardPadding = 12.0;
const _modelGap = 12.0;

/// One glyph of "Nạp nhiên liệu": Chíp names it, the child writes it without
/// a model and taps "Xong". Right first time fills one notch of the tank,
/// right after one miss half a notch; a second miss shows the glyph and
/// moves on with nothing.
class FuelItem extends ConsumerStatefulWidget {
  const FuelItem({
    required this.glyph,
    required this.group,
    required this.step,
    required this.fuel,
    required this.onDone,
    super.key,
  });

  final Glyph glyph;
  final GlyphRuling? group;
  final int step;

  /// Notches already in the tank (0–8).
  final double fuel;

  /// Called once with the notches gained and whether it was right first time.
  final void Function(double gained, bool firstTry) onDone;

  @override
  ConsumerState<FuelItem> createState() => _FuelItemState();
}

class _FuelItemState extends ConsumerState<FuelItem>
    with SingleTickerProviderStateMixin {
  late final Glyph _model = glyphInGroup(widget.glyph, widget.group);
  late final GradeConfig _config = dictationConfig(widget.glyph, widget.group);
  late final GradeConfig _barConfig =
      dictationConfig(widget.glyph, widget.group, bar: true);
  late final AnimationController _flash;
  late final Speaker _speaker = ref.read(speakerProvider);

  final List<Stroke> _ink = [];
  bool _faded = false;
  int _misses = 0;
  double _gained = 0;
  List<Stroke>? _flashStrokes;
  bool _over = false;
  SpeechWait? _wait;
  Timer? _after;

  String _chip = AppImages.chipMain;
  late String _message = _prompt;

  String get _prompt => 'Nạp ${widget.glyph.spokenName} nào!';

  @override
  void initState() {
    super.initState();
    _flash = AnimationController(vsync: this, duration: _flashDuration);
    _speaker.speak(_message);
  }

  @override
  void dispose() {
    _wait?.cancel();
    _after?.cancel();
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
    setState(() {
      if (_faded) {
        _ink.clear();
        _faded = false;
      }
      _flash.reset();
      _ink.add(drawn);
    });
  }

  Future<void> _check() async {
    if (_over || _ink.isEmpty || _faded) return;
    final result = gradeDictation(_model, List.of(_ink), _config,
        barConfig: _barConfig, isBar: isShortBar);
    if (result.ok) {
      _over = true;
      final gained = fuelFor(misses: _misses, correct: true);
      setState(() => _gained = gained);
      final line =
          _misses == 0 ? 'Tuyệt! Đầy một nấc!' : 'Được rồi! Thêm nửa nấc!';
      if (!await _say(line, AppImages.chipThumb, atLeast: _moveOnDelay)) {
        return;
      }
      widget.onDone(gained, _misses == 0);
      return;
    }
    _misses++;
    if (_misses >= 2) {
      _over = true;
      setState(() => _faded = true);
      if (!await _say(
          'Chữ này đây, mình viết chữ khác nhé!', AppImages.chipEncourage)) {
        return;
      }
      setState(() => _flashStrokes = _model.strokes);
      _flash.forward(from: 0);
      _after = Timer(_flashDuration, () {
        if (mounted) widget.onDone(0, false);
      });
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
    if (_over || !_faded) return;
    setState(() => _flashStrokes = [_model.strokes[index]]);
    _flash.forward(from: 0);
  }

  void _listen() => _speaker.speak(_prompt);

  void _clear() {
    if (_over) return;
    _flash.reset();
    setState(() {
      _ink.clear();
      _faded = false;
    });
  }

  bool get _canCheck => !_over && _ink.isNotEmpty && !_faded;

  @override
  Widget build(BuildContext context) {
    final formFactor = context.formFactor;
    final tablet = formFactor != FormFactor.phone;
    final header = SessionHeader(
      title: 'Nạp nhiên liệu',
      step: widget.step,
      totalSteps: fuelRoundSize,
      onBack: () => Navigator.of(context).maybePop(),
    );
    final button = tablet ? TabletSizes.kidTarget : 64.0;
    final body = Column(
      children: [
        header,
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _paperCard()),
              const SizedBox(width: 12),
              FuelTank(
                key: const ValueKey('fuel-tank'),
                fuel: widget.fuel + _gained,
                width: tablet ? 64 : 40,
              ),
            ],
          ),
        ),
        SizedBox(height: tablet ? 16 : 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Image.asset(_chip,
                width: tablet ? 120 : 88,
                height: tablet ? 120 : 88,
                fit: BoxFit.contain),
            const SizedBox(width: 8),
            Expanded(child: SpeechBubble(text: _message)),
          ],
        ),
        SizedBox(height: tablet ? 14 : 8),
        Row(
          children: [
            Expanded(
              child: DictationButton(
                  label: 'Nghe lại', onTap: _listen, height: button),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DictationButton(
                  label: 'Xóa', onTap: _over ? null : _clear, height: button),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DictationButton(
                label: 'Xong',
                onTap: _canCheck ? _check : null,
                height: button,
                primary: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints:
                BoxConstraints(maxWidth: tablet ? 760 : _contentMaxWidth),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: tablet ? 32 : 16),
              child: tablet ? TabletTextScale(child: body) : body,
            ),
          ),
        ),
      ),
    );
  }

  Widget _paperCard() {
    final modelSize = context.isTablet ? 150.0 : 120.0;
    final model = GlyphModelCard(
      key: const ValueKey('fuel-model'),
      model: _model,
      size: modelSize,
    );
    return AppCard(
      padding: const EdgeInsets.all(_cardPadding),
      child: LayoutBuilder(
        builder: (context, c) {
          // Room above the square paper: the model goes there; otherwise it
          // sits on the paper's top-left corner and ink passes under it.
          final above = c.maxHeight - c.maxWidth >= modelSize + _modelGap;
          final side = above
              ? math.min(c.maxWidth, c.maxHeight - modelSize - _modelGap)
              : c.biggest.shortestSide;
          final paper = SizedBox(
            width: side,
            height: side,
            child: Stack(
              children: [
                Positioned.fill(
                    child: RuledPaper(ruling: _model.ruling, grid: true)),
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
                      inked: List.of(_ink),
                    ),
                  ),
                ),
                if (!above) Positioned(left: 0, top: 0, child: model),
              ],
            ),
          );
          if (!above) return Center(child: paper);
          return Column(
            children: [
              Align(alignment: Alignment.centerLeft, child: model),
              const SizedBox(height: _modelGap),
              Expanded(child: Center(child: paper)),
            ],
          );
        },
      ),
    );
  }
}

/// The rocket's fuel tank: [fuelRoundSize] notches, filled to [fuel].
class FuelTank extends StatelessWidget {
  const FuelTank({required this.fuel, this.width = 40, super.key});

  final double fuel;
  final double width;

  @override
  Widget build(BuildContext context) {
    final level = (fuel / fuelRoundSize).clamp(0.0, 1.0);
    return Semantics(
      label: 'Nhiên liệu ${fuel.toStringAsFixed(fuel % 1 == 0 ? 0 : 1)} '
          'trên $fuelRoundSize nấc',
      child: SizedBox(
        width: width,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: level),
          duration: MediaQuery.maybeOf(context)?.disableAnimations ?? false
              ? Duration.zero
              : const Duration(milliseconds: 500),
          curve: Curves.easeOutBack,
          builder: (context, v, _) =>
              CustomPaint(painter: _TankPainter(v.clamp(0.0, 1.0))),
        ),
      ),
    );
  }
}

class _TankPainter extends CustomPainter {
  _TankPainter(this.level);

  final double level;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
        Offset.zero & size, Radius.circular(size.width / 2));
    canvas.drawRRect(r, Paint()..color = AppColors.card);
    canvas.save();
    canvas.clipRRect(r);
    final fillTop = size.height * (1 - level);
    canvas.drawRect(
      Rect.fromLTRB(0, fillTop, size.width, size.height),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [AppColors.primary, AppColors.accent],
        ).createShader(Offset.zero & size),
    );
    final tick = Paint()
      ..color = AppColors.text.withOpacity(0.18)
      ..strokeWidth = 2;
    for (var i = 1; i < fuelRoundSize; i++) {
      final y = size.height * i / fuelRoundSize;
      canvas.drawLine(
          Offset(size.width * 0.25, y), Offset(size.width * 0.75, y), tick);
    }
    canvas.restore();
    canvas.drawRRect(
      r,
      Paint()
        ..color = AppColors.text.withOpacity(0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_TankPainter oldDelegate) => oldDelegate.level != level;
}
