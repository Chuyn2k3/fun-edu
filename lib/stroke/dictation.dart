import 'dart:math' as math;

import 'geometry.dart';
import 'glyph.dart';
import 'grader.dart';

/// Why a dictated glyph (written without the model) was not accepted.
enum DictationError {
  missingStroke,
  extraStroke,
  wrongSize,
  tooShort,
  wrongDirection,
  offPath,
  wrongOrder,
}

/// The grade of a whole glyph written from dictation.
class DictationResult {
  const DictationResult({
    required this.ok,
    this.firstWrong,
    this.error,
    this.aligned = const [],
    this.perStroke = const [],
  });

  final bool ok;

  /// Index of the first wrong model stroke; null when [ok].
  final int? firstWrong;
  final DictationError? error;

  /// The child's strokes moved and scaled onto the model's box (same
  /// coordinates as the model). Empty for a stroke-count error.
  final List<Stroke> aligned;

  /// One result per stroke; empty for a stroke-count or size error.
  final List<StrokeResult> perStroke;
}

/// The child's glyph may be this much smaller / bigger than the model.
const dictationMinScale = 0.6;
const dictationMaxScale = 1.6;

/// A dot may be a dash at most this long, as a fraction of the glyph's size.
const dictationDotMaxLength = 0.25;

({double x0, double y0, double x1, double y1}) _box(List<Stroke> strokes) {
  var x0 = double.infinity, y0 = double.infinity;
  var x1 = double.negativeInfinity, y1 = double.negativeInfinity;
  for (final s in strokes) {
    for (final p in s.points) {
      x0 = math.min(x0, p.x);
      y0 = math.min(y0, p.y);
      x1 = math.max(x1, p.x);
      y1 = math.max(y1, p.y);
    }
  }
  return (x0: x0, y0: y0, x1: x1, y1: y1);
}

DictationError _fromStroke(StrokeError e) => switch (e) {
      StrokeError.tooShort => DictationError.tooShort,
      StrokeError.wrongDirection => DictationError.wrongDirection,
      StrokeError.offPath => DictationError.offPath,
      StrokeError.wrongOrder => DictationError.wrongOrder,
    };

/// Grades [drawn] (all strokes the child wrote) against [model], both in
/// the same window coordinates. The child's glyph is first moved and scaled
/// (one factor) so its box matches the model's, so a well-formed glyph
/// written a little off-place or off-size passes; each stroke is then
/// graded in order with [gradeStroke] and [config] — or [barConfig] for
/// model strokes that are short straight bars ([isBar]).
DictationResult gradeDictation(
  Glyph model,
  List<Stroke> drawn,
  GradeConfig config, {
  GradeConfig? barConfig,
  bool Function(Stroke model, GradeConfig config)? isBar,
  double minScale = dictationMinScale,
  double maxScale = dictationMaxScale,
}) {
  GradeConfig configFor(int j) =>
      barConfig != null && isBar != null && isBar(model.strokes[j], config)
          ? barConfig
          : config;
  final n = model.strokes.length;
  if (drawn.length < n) {
    return DictationResult(
        ok: false,
        firstWrong: drawn.length,
        error: DictationError.missingStroke);
  }
  if (drawn.length > n) {
    return DictationResult(
        ok: false, firstWrong: n, error: DictationError.extraStroke);
  }
  if (drawn.any((s) =>
      s.points.isEmpty ||
      s.points.any((p) => !p.x.isFinite || !p.y.isFinite))) {
    return const DictationResult(
        ok: false, firstWrong: 0, error: DictationError.offPath);
  }

  final bd = _box(drawn), bm = _box(model.strokes);
  final sd = math.max(bd.x1 - bd.x0, bd.y1 - bd.y0);
  final sm = math.max(bm.x1 - bm.x0, bm.y1 - bm.y0);
  var scale = 1.0;
  if (sd > 1e-6 && sm > 1e-6) {
    scale = sm / sd;
    final size = 1 / scale; // the child's size relative to the model
    if (size < minScale || size > maxScale) {
      return const DictationResult(
          ok: false, firstWrong: 0, error: DictationError.wrongSize);
    }
  }
  final cdx = (bd.x0 + bd.x1) / 2, cdy = (bd.y0 + bd.y1) / 2;
  final cmx = (bm.x0 + bm.x1) / 2, cmy = (bm.y0 + bm.y1) / 2;
  final aligned = [
    for (final s in drawn)
      Stroke([
        for (final p in s.points)
          Point2((p.x - cdx) * scale + cmx, (p.y - cdy) * scale + cmy),
      ]),
  ];

  // A dot (of i) must be written as a dot: a tap or a short dash, at most
  // [dictationDotMaxLength] of the glyph's size, never a long stroke that
  // merely ends near it.
  bool isDot(Stroke s) =>
      s.points.length == 1 || pathLength(s.points) < config.dotLength;
  final results = [
    for (var i = 0; i < n; i++)
      isDot(model.strokes[i]) &&
              pathLength(aligned[i].points) > dictationDotMaxLength * sm
          ? StrokeResult(
              ok: false,
              error: StrokeError.offPath,
              deviation: pathLength(aligned[i].points),
            )
          : gradeStroke(aligned[i], model.strokes[i], configFor(i)),
  ];
  final wrong = results.indexWhere((r) => !r.ok);
  if (wrong < 0) {
    return DictationResult(ok: true, aligned: aligned, perStroke: results);
  }
  var error = _fromStroke(results[wrong].error!);
  for (var j = 0; j < n; j++) {
    if (j == wrong) continue;
    final other = gradeStroke(aligned[wrong], model.strokes[j], configFor(j));
    if (other.ok || other.error == StrokeError.wrongDirection) {
      error = DictationError.wrongOrder;
      break;
    }
  }
  return DictationResult(
    ok: false,
    firstWrong: wrong,
    error: error,
    aligned: aligned,
    perStroke: results,
  );
}
