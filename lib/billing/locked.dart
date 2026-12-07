import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ui/feedback/app_toast.dart';
import '../ui/theme/tokens.dart';
import '../voice/speaker.dart';
import 'free_tier.dart';
import 'unlock_store.dart';

/// What Chíp says when the kid taps something the lifetime unlock opens.
const lockedLine = 'Phần này ba mẹ mở giúp bé nhé!';

void sayLocked(WidgetRef ref) {
  ref.read(speakerProvider).speak(lockedLine);
  showAppToast(null, lockedLine);
}

/// True when the unlock is known to be off (padlocks never flash for a paying
/// kid while it is read).
bool knownLocked(WidgetRef ref) => ref.watch(unlockKnownProvider) == false;

/// True when [subject]'s level [index] needs the lifetime unlock now.
bool isPaidLocked(WidgetRef ref, String subject, int index) =>
    knownLocked(ref) && !isLevelFree(subject, index);

/// [child] with a small padlock in its top-left corner when [locked]. The
/// child keeps full colour so its words keep their contrast.
class PaidLock extends StatelessWidget {
  const PaidLock({
    required this.locked,
    required this.id,
    required this.child,
    super.key,
  });

  final bool locked;

  /// Makes the padlock's key: `paid-lock-<id>`.
  final String id;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!locked) return child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          left: 6,
          top: 6,
          child: IgnorePointer(
            child: Container(
              key: ValueKey('paid-lock-$id'),
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: AppColors.text,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.lock_rounded,
                  size: 16, color: AppColors.card),
            ),
          ),
        ),
      ],
    );
  }
}
