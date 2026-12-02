import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../billing/purchase_service.dart';
import '../../billing/unlock_store.dart';
import '../../ui/feedback/feedback.dart';
import '../../ui/theme/depth.dart';
import '../../ui/theme/tokens.dart';
import 'parent_card.dart';

/// "ChipChip trọn đời" in Góc ba mẹ (behind the parent gate): buy or restore
/// the lifetime unlock, or see that it is on and where it came from.
class LifetimeCard extends ConsumerStatefulWidget {
  const LifetimeCard({super.key});

  @override
  ConsumerState<LifetimeCard> createState() => _LifetimeCardState();
}

class _LifetimeCardState extends ConsumerState<LifetimeCard> {
  bool? _available;
  String? _price;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadStore();
  }

  Future<void> _loadStore() async {
    final s = ref.read(purchaseServiceProvider);
    final available = await s.available();
    final price = available ? await s.price() : null;
    if (!mounted) return;
    setState(() {
      _available = available;
      _price = price;
    });
  }

  Future<void> _run(Future<void> Function() action, String failure) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) showAppToast(context, failure, kind: AppToastKind.warning);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(unlockProvider).valueOrNull;
    final service = ref.read(purchaseServiceProvider);
    return ParentCard(
      title: 'ChipChip trọn đời',
      child: state?.unlocked ?? false
          ? _unlocked(state!)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Mở toàn bộ chữ cái, chữ hoa, dấu thanh và mọi cấp Toán, '
                  'Tiếng Việt, Tiếng Anh, Đảo Khám phá. Mua một lần, dùng mãi '
                  'cho cả gia đình khi ba mẹ đăng nhập.',
                  style: TextStyle(fontSize: 15, color: AppColors.text, height: 1.35),
                ),
                const SizedBox(height: 14),
                _Button(
                  label: _price == null
                      ? 'Mở khóa trọn đời'
                      : 'Mở khóa trọn đời · $_price',
                  primary: true,
                  onTap: _available == true && !_busy
                      ? () => _run(service.buy, 'Chưa mua được, ba mẹ thử lại nhé.')
                      : null,
                ),
                const SizedBox(height: 10),
                _Button(
                  label: 'Khôi phục giao dịch',
                  onTap: _available == true && !_busy
                      ? () => _run(service.restore,
                          'Chưa khôi phục được, ba mẹ thử lại nhé.')
                      : null,
                ),
                if (_available == false) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Chưa kết nối được App Store / Google Play trên máy này.',
                    style: TextStyle(fontSize: 14, color: AppColors.textMuted),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _unlocked(UnlockState s) => Row(
        children: [
          const Icon(Icons.verified_rounded, color: AppColors.onlineInk, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Đã mở khóa trọn đời',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: AppColors.text,
                  ),
                ),
                Text(
                  s.sources.contains(UnlockSource.family)
                      ? 'cho cả gia đình'
                      : 'trên máy này',
                  style: const TextStyle(fontSize: 14, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ],
      );
}

class _Button extends StatelessWidget {
  const _Button({required this.label, required this.onTap, this.primary = false});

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
