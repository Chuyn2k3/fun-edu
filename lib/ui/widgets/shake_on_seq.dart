import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Shakes its child sideways when [seq] grows (skipped under reduce motion).
class ShakeOnSeq extends StatefulWidget {
  const ShakeOnSeq({required this.seq, required this.child, super.key});

  final int seq;
  final Widget child;

  @override
  State<ShakeOnSeq> createState() => ShakeOnSeqState();
}

class ShakeOnSeqState extends State<ShakeOnSeq>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void didUpdateWidget(ShakeOnSeq oldWidget) {
    super.didUpdateWidget(oldWidget);
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.seq > oldWidget.seq && widget.seq != 0 && !reduce) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = _c.value;
        // Damped wobble: 3 swings, 9 pt at most.
        final dx = math.sin(t * math.pi * 6) * 9 * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: widget.child,
    );
  }
}
