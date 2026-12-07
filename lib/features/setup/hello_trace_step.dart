import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../stroke/glyph.dart';
import '../../stroke/glyph_repository.dart';
import '../../stroke/glyph_session.dart';
import '../../stroke/grader.dart';
import '../../ui/assets.dart';
import '../../ui/layout/form_factor.dart';
import '../../ui/theme/tokens.dart';
import '../../ui/widgets/primary_button.dart';
import '../../voice/speaker.dart';
import '../trace/trace_pad.dart';
import '../writing/ruled_paper.dart';

/// The first letter a new kid writes, before any setup: one round stroke.
const helloGlyphId = 'chu-o';

/// Failed strokes after which Chíp counts the letter as done anyway: the
/// first minute must end in a win.
const helloMaxMisses = 3;

const helloGreeting =
    'Chào bé! Mình là Chíp Chíp. Bé lấy ngón tay tô chữ o cùng Chíp nhé!';
const helloPraise = 'Giỏi quá! Bé vừa viết chữ o đầu tiên rồi!';

String _hint(StrokeError e) => switch (e) {
      StrokeError.tooShort => 'Tô dài thêm chút nữa nhé!',
      StrokeError.wrongDirection => 'Thử tô theo chiều mũi tên nhé!',
      StrokeError.offPath => 'Đi theo đường chấm nhé!',
      StrokeError.wrongOrder => 'Tô nét này sau nhé!',
    };

/// First-run "3 phút đầu": the kid traces a letter with Chíp and gets a
/// sticker before the parent steps. Nothing is saved (there is no kid yet)
/// and nothing goes over the network.
class HelloTraceStep extends ConsumerStatefulWidget {
  const HelloTraceStep({super.key, required this.onDone});

  /// Moves on to the parent steps (after the win, or "Ba mẹ bỏ qua").
  final VoidCallback onDone;

  @override
  ConsumerState<HelloTraceStep> createState() => _HelloTraceStepState();
}

class _HelloTraceStepState extends ConsumerState<HelloTraceStep> {
  GlyphSession? _session;
  Glyph? _source;
  final List<Stroke> _inked = [];
  String? _hintText;
  int _misses = 0;
  bool _won = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ref.read(speakerProvider).speak(helloGreeting));
    });
  }

  GlyphSession _sessionFor(Glyph g) {
    if (!identical(g, _source)) {
      _source = g;
      _session = GlyphSession(g.inWindow());
    }
    return _session!;
  }

  void _win() {
    setState(() {
      _won = true;
      _hintText = null;
    });
    unawaited(ref.read(speakerProvider).speak(helloPraise));
  }

  void _onStroke(GlyphSession session, Stroke drawn) {
    if (_won || session.isComplete) return;
    final result = session.submit(drawn);
    if (result.ok) {
      _inked.add(drawn);
      if (session.isComplete) return _win();
      setState(() => _hintText = 'Đúng rồi! Tô tiếp nhé!');
      return;
    }
    _misses++;
    if (_misses >= helloMaxMisses) {
      // Fill in the rest so the letter is whole, then celebrate.
      _inked.addAll(session.glyph.strokes.skip(session.currentIndex));
      return _win();
    }
    final hint = _hint(result.error!);
    setState(() => _hintText = hint);
    unawaited(ref.read(speakerProvider).speak(hint));
  }

  @override
  Widget build(BuildContext context) {
    final tablet = context.isTablet;
    final glyph = ref.watch(glyphProvider(helloGlyphId)).valueOrNull;
    final maxSide = tablet ? 400.0 : 300.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ExcludeSemantics(
              child: Image.asset(
                _won ? AppImages.chipJoy : AppImages.chipMain,
                height: tablet ? 110 : 76,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _won ? helloPraise : 'Chào bé! Bé tô chữ o cùng Chíp nhé!',
                key: const ValueKey('hello-title'),
                style: TextStyle(
                  fontSize: tablet ? 30 : 22,
                  fontWeight: FontWeight.w900,
                  color: AppColors.text,
                  height: 1.25,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, box) {
            final padSide = box.maxWidth.clamp(0.0, maxSide);
            return Center(
              child: SizedBox.square(
                dimension: padSide,
                child: _won
                    ? _Sticker(size: padSide)
                    : glyph == null
                        // Loads in a blink; no spinner on the first screen.
                        ? const SizedBox.shrink()
                        : _pad(_sessionFor(glyph)),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: tablet ? 40 : 32,
          child: Text(
            _won ? 'Chíp tặng bé nhãn dán đầu tiên!' : (_hintText ?? ''),
            key: const ValueKey('hello-hint'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: tablet ? 24 : 18,
              fontWeight: FontWeight.w800,
              color: AppColors.primaryOnTint,
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (_won)
          PrimaryButton(label: 'Gọi ba mẹ nào!', onPressed: widget.onDone)
        else
          Center(
            child: TextButton(
              key: const ValueKey('hello-skip'),
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: AppColors.textMuted,
              ),
              onPressed: widget.onDone,
              child: const Text(
                'Ba mẹ bỏ qua',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ),
      ],
    );
  }

  Widget _pad(GlyphSession session) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppRadii.tile),
        border: Border.all(color: AppColors.primary, width: 2),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.tile - 2),
        child: Stack(
          fit: StackFit.expand,
          children: [
            RuledPaper(ruling: session.glyph.ruling),
            TracePad(
              key: const ValueKey('hello-pad'),
              onStrokeEnd: (s) => _onStroke(session, s),
              guide: session.glyph.strokes,
              inked: List.of(_inked),
            ),
            if (!session.isComplete)
              IgnorePointer(
                child: CustomPaint(
                  key: const ValueKey('hello-start'),
                  painter: HelloStartPainter(
                    session.glyph.strokes[session.currentIndex],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Where to put the finger: a green dot on the stroke's start and a small
/// arrow along its first stretch.
class HelloStartPainter extends CustomPainter {
  HelloStartPainter(this.stroke);

  final Stroke stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = stroke.points;
    if (pts.isEmpty) return;
    final side = size.shortestSide;
    Offset at(int i) => Offset(pts[i].x * side, pts[i].y * side);
    final start = at(0);
    // The arrow points at the first point a little way along the stroke.
    var ahead = start;
    for (var i = 1; i < pts.length; i++) {
      ahead = at(i);
      if ((ahead - start).distance >= side * 0.12) break;
    }
    final dir = ahead - start;
    if (dir.distance > 0) {
      final u = dir / dir.distance;
      final tip = start + u * side * 0.13;
      final n = Offset(-u.dy, u.dx);
      final head = Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo((tip - u * side * 0.05 + n * side * 0.035).dx,
            (tip - u * side * 0.05 + n * side * 0.035).dy)
        ..lineTo((tip - u * side * 0.05 - n * side * 0.035).dx,
            (tip - u * side * 0.05 - n * side * 0.035).dy)
        ..close();
      canvas.drawLine(
        start,
        tip - u * side * 0.04,
        Paint()
          ..color = AppColors.onlineInk
          ..strokeWidth = side * 0.018
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawPath(head, Paint()..color = AppColors.onlineInk);
    }
    canvas.drawCircle(start, side * 0.045, Paint()..color = AppColors.online);
    canvas.drawCircle(
      start,
      side * 0.045,
      Paint()
        ..color = AppColors.onlineInk
        ..style = PaintingStyle.stroke
        ..strokeWidth = side * 0.01,
    );
  }

  @override
  bool shouldRepaint(HelloStartPainter oldDelegate) =>
      !identical(oldDelegate.stroke, stroke);
}

/// The sticker pops in (still under reduce motion).
class _Sticker extends StatelessWidget {
  const _Sticker({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final image = Image.asset(
      AppImages.stickerRareChipWrite,
      key: const ValueKey('hello-sticker'),
      width: size * 0.85,
      height: size * 0.85,
      fit: BoxFit.contain,
      semanticLabel: 'Nhãn dán Chíp tập viết',
    );
    if (still) return Center(child: image);
    return Center(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.3, end: 1),
        duration: const Duration(milliseconds: 450),
        curve: Curves.elasticOut,
        builder: (_, v, child) => Transform.scale(scale: v, child: child),
        child: image,
      ),
    );
  }
}
