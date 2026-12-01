import 'dart:math' as math;

/// "Nạp nhiên liệu": a round of 8 glyphs written from Chíp's voice; right
/// glyphs fill the rocket's tank, then it launches as high as the fuel lets
/// it. Pure rules, no Flutter, no network.
const fuelRoundSize = 8;

/// How high the rocket gets.
enum FuelMilestone { none, clouds, moon, mars, saturn }

String fuelMilestoneName(FuelMilestone m) => switch (m) {
      FuelMilestone.none => '',
      FuelMilestone.clouds => 'Mây',
      FuelMilestone.moon => 'Mặt Trăng',
      FuelMilestone.mars => 'Sao Hỏa',
      FuelMilestone.saturn => 'Sao Thổ',
    };

/// The milestone [fuel] (0–8 notches) reaches: 2 clouds, 4 moon, 6 mars,
/// 8 saturn.
FuelMilestone fuelMilestoneFor(double fuel) {
  if (fuel >= 8) return FuelMilestone.saturn;
  if (fuel >= 6) return FuelMilestone.mars;
  if (fuel >= 4) return FuelMilestone.moon;
  if (fuel >= 2) return FuelMilestone.clouds;
  return FuelMilestone.none;
}

/// Notches for one glyph: right first time 1, right after one miss ½,
/// otherwise 0.
double fuelFor({required int misses, required bool correct}) {
  if (!correct) return 0;
  return switch (misses) { 0 => 1, 1 => 0.5, _ => 0 };
}

/// [fuelRoundSize] glyphs: the [retry] ones still eligible first, then the
/// others shuffled, reshuffled again when they run out; never the same
/// glyph twice in a row (unless only one is eligible).
List<String> pickFuelRound(
  List<String> eligible,
  math.Random rng, {
  Set<String> retry = const {},
}) {
  if (eligible.isEmpty) return const [];
  final out = <String>[
    ...([
      for (final id in eligible)
        if (retry.contains(id)) id,
    ]..shuffle(rng)),
  ];
  var bag = <String>[];
  var guard = 0;
  while (out.length < fuelRoundSize && guard++ < 1000) {
    if (bag.isEmpty) {
      bag = [
        for (final id in eligible)
          if (!out.contains(id) || out.length >= eligible.length) id,
      ]..shuffle(rng);
      if (bag.isEmpty) bag = List.of(eligible)..shuffle(rng);
    }
    final next = bag.removeAt(0);
    if (out.isNotEmpty && next == out.last && eligible.length > 1) {
      bag.add(next);
      continue;
    }
    out.add(next);
  }
  return out.take(fuelRoundSize).toList();
}
