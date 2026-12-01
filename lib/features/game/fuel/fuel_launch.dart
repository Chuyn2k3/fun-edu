import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../game/fuel/fuel_rules.dart';
import '../../../ui/assets.dart';
import '../../../ui/layout/form_factor.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/widgets/speech_bubble.dart';
import '../../../voice/speaker.dart';
import '../../dictation/dictation_item.dart';
import '../game_widgets.dart';

/// The launch at the end of a "Nạp nhiên liệu" round: the kid's rocket
/// flies up past the milestones as far as [fuel] (0–8 notches) takes it.
/// With reduce motion it is shown at once where it ends.
class FuelLaunch extends ConsumerStatefulWidget {
  const FuelLaunch({
    required this.rocketAsset,
    required this.fuel,
    required this.newRecord,
    required this.onAgain,
    required this.onBack,
    super.key,
  });

  final String rocketAsset;
  final double fuel;
  final bool newRecord;
  final VoidCallback onAgain;
  final VoidCallback onBack;

  static const flight = Duration(milliseconds: 2500);

  @override
  ConsumerState<FuelLaunch> createState() => _FuelLaunchState();
}

/// Heights (0 = ground, 1 = top of the sky) of the milestones.
const _heights = {
  FuelMilestone.clouds: 0.25,
  FuelMilestone.moon: 0.5,
  FuelMilestone.mars: 0.72,
  FuelMilestone.saturn: 0.92,
};

class _FuelLaunchState extends ConsumerState<FuelLaunch>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fly =
      AnimationController(vsync: this, duration: FuelLaunch.flight);
  late final Speaker _speaker = ref.read(speakerProvider);
  late final FuelMilestone _reached = fuelMilestoneFor(widget.fuel);

  String get _line => _reached == FuelMilestone.none
      ? 'Tên lửa bay lên một chút rồi! Lần sau mình nạp thêm nhé!'
      : 'Tên lửa bay tới ${fuelMilestoneName(_reached)}!';

  /// Where the rocket ends: the reached milestone, a little hop below clouds.
  double get _target =>
      _heights[_reached] ?? (0.04 + 0.08 * widget.fuel.clamp(0, 2));

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.of(context).disableAnimations) {
      _fly.value = 1;
    } else {
      _fly.forward();
    }
    _speaker.speak(widget.newRecord ? '$_line Kỷ lục mới!' : _line);
  }

  @override
  void dispose() {
    _fly.dispose();
    _speaker.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tablet = context.isTablet;
    final button = tablet ? TabletSizes.kidTarget : 64.0;
    return Scaffold(
      backgroundColor: GameColors.spaceTop,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(tablet ? 32 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: LayoutBuilder(builder: (context, c) {
                    final h = c.maxHeight, w = c.maxWidth;
                    final rocket = (tablet ? 120.0 : 84.0);
                    return Stack(
                      children: [
                        Positioned.fill(
                          child:
                              DecoratedBox(decoration: spaceCardDecoration()),
                        ),
                        const Positioned.fill(
                          child: CustomPaint(painter: SpaceSkyPainter()),
                        ),
                        for (final e in _heights.entries)
                          Positioned(
                            left: 16,
                            top: (1 - e.value) * (h - rocket),
                            child: _Milestone(e.key,
                                reached: e.key.index <= _reached.index),
                          ),
                        AnimatedBuilder(
                          animation: _fly,
                          builder: (_, child) {
                            final t = Curves.easeOutCubic.transform(_fly.value);
                            final y = (1 - _target * t) * (h - rocket);
                            return Positioned(
                              left: w / 2 - rocket / 2,
                              top: y,
                              width: rocket,
                              height: rocket,
                              child: child!,
                            );
                          },
                          child: Image.asset(widget.rocketAsset,
                              fit: BoxFit.contain),
                        ),
                      ],
                    );
                  }),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Image.asset(AppImages.chipJoy,
                      width: tablet ? 120 : 80,
                      height: tablet ? 120 : 80,
                      fit: BoxFit.contain),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.newRecord)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 6),
                            child: Text(
                              'Kỷ lục mới!',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: AppColors.card,
                              ),
                            ),
                          ),
                        SpeechBubble(text: _line),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DictationButton(
                      label: 'Chơi tiếp',
                      onTap: widget.onAgain,
                      height: button,
                      primary: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DictationButton(
                      label: 'Về Góc Chơi',
                      onTap: widget.onBack,
                      height: button,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Milestone extends StatelessWidget {
  const _Milestone(this.m, {required this.reached});

  final FuelMilestone m;
  final bool reached;

  @override
  Widget build(BuildContext context) {
    final Widget icon = switch (m) {
      FuelMilestone.clouds =>
        const Icon(Icons.cloud_rounded, color: GameColors.star, size: 34),
      FuelMilestone.moon => const Icon(Icons.nightlight_round,
          color: GameColors.fuelGold, size: 32),
      FuelMilestone.mars => Container(
          width: 30,
          height: 30,
          decoration: const BoxDecoration(
              color: GameColors.marsRed, shape: BoxShape.circle),
        ),
      _ => Image.asset(AppImages.planet, width: 40, height: 40),
    };
    return Opacity(
      opacity: reached ? 1 : 0.55,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(width: 6),
          Text(
            fuelMilestoneName(m),
            style: const TextStyle(
              color: GameColors.star,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}
