import 'package:flutter/material.dart';

import '../../ui/theme/depth.dart';
import '../../ui/theme/tokens.dart';

/// White rounded card with a bold title, shared by the parent-corner tabs.
class ParentCard extends StatelessWidget {
  const ParentCard({super.key, this.title, required this.child});

  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: raisedDecoration(),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null) ...[
              Text(
                title!,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 10),
            ],
            child,
          ],
        ),
      ),
    );
  }
}

/// A parent-corner button (≥ 52 tall): filled when [primary] and enabled.
class ParentButton extends StatelessWidget {
  const ParentButton(
      {required this.label,
      required this.onTap,
      this.primary = false,
      super.key});

  final String label;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final filled = primary && enabled;
    return Material(
      type: MaterialType.transparency,
      child: Ink(
        decoration: filled
            ? BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(AppRadii.tile),
              )
            : raisedDecoration(radius: AppRadii.tile),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.tile),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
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
    );
  }
}
