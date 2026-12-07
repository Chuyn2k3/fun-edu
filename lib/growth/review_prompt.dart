import 'dart:async';
import 'dart:io' show Platform;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_review/in_app_review.dart';

import '../data/app_database.dart';
import '../parent/screens/parent_card.dart';
import '../progress/progress_repository.dart';
import '../ui/theme/tokens.dart';

/// `app_settings` keys: the device's own, kept when kid data is wiped.
const reviewNextKey = 'review.next';
const reviewAsksKey = 'review.asks';

const reviewMinLearnedDays = 3;
const reviewMaxAsks = 3;
const reviewLaterPause = Duration(days: 14);
const reviewRatedPause = Duration(days: 120);

const reviewCardTitle = 'Ba mẹ thấy ChipChip có ích không?';

/// When the parent corner may invite a store review: the kid has learned on
/// at least [reviewMinLearnedDays] days, fewer than [reviewMaxAsks] asks so
/// far, and any pause is over.
class ReviewPromptStore {
  ReviewPromptStore(this._db, {DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  Future<String?> _get(String key) async =>
      (await (_db.select(_db.appSettings)..where((t) => t.key.equals(key)))
              .getSingleOrNull())
          ?.value;

  Future<void> _set(String key, String value) =>
      _db.into(_db.appSettings).insertOnConflictUpdate(
            AppSettingsCompanion.insert(
                key: key, value: value, updatedAt: Value(DateTime.now())),
          );

  Future<int> _asks() async =>
      int.tryParse(await _get(reviewAsksKey) ?? '') ?? 0;

  Future<bool> isDue(int kidId) async {
    if (await _asks() >= reviewMaxAsks) return false;
    final next = DateTime.tryParse(await _get(reviewNextKey) ?? '');
    if (next != null && _now().isBefore(next)) return false;
    final days = await ProgressRepository(_db, kidId: kidId).totalLearnedDays();
    return days >= reviewMinLearnedDays;
  }

  Future<void> later() =>
      _set(reviewNextKey, _now().add(reviewLaterPause).toIso8601String());

  Future<void> rated() async {
    await _set(reviewAsksKey, '${await _asks() + 1}');
    await _set(reviewNextKey, _now().add(reviewRatedPause).toIso8601String());
  }
}

/// Opens the operating system's own review sheet (no network from the app).
abstract class ReviewGateway {
  Future<void> ask();
}

class InAppReviewGateway implements ReviewGateway {
  @override
  Future<void> ask() async {
    final review = InAppReview.instance;
    if (await review.isAvailable()) await review.requestReview();
  }
}

class NoReviewGateway implements ReviewGateway {
  @override
  Future<void> ask() async {}
}

final reviewGatewayProvider = Provider<ReviewGateway>((ref) {
  final mobile = !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android) &&
      Platform.environment['FLUTTER_TEST'] != 'true';
  return mobile ? InAppReviewGateway() : NoReviewGateway();
});

final reviewClockProvider =
    Provider<DateTime Function()>((ref) => DateTime.now);

final reviewDueProvider =
    FutureProvider.autoDispose.family<bool, int>((ref, kidId) {
  final store = ReviewPromptStore(ref.watch(databaseProvider),
      now: ref.watch(reviewClockProvider));
  return store.isDue(kidId);
});

/// "Ba mẹ thấy ChipChip có ích không?" at the top of the progress tab (the
/// parent corner is behind the parent gate). Nothing when not due.
class ReviewCard extends ConsumerStatefulWidget {
  const ReviewCard({required this.kidId, super.key});

  final int kidId;

  @override
  ConsumerState<ReviewCard> createState() => _ReviewCardState();
}

class _ReviewCardState extends ConsumerState<ReviewCard> {
  bool _gone = false;

  ReviewPromptStore get _store => ReviewPromptStore(ref.read(databaseProvider),
      now: ref.read(reviewClockProvider));

  Future<void> _rate() async {
    setState(() => _gone = true);
    await _store.rated();
    try {
      await ref.read(reviewGatewayProvider).ask();
    } catch (e) {
      debugPrint('review sheet failed: $e');
    }
  }

  Future<void> _later() async {
    setState(() => _gone = true);
    await _store.later();
  }

  @override
  Widget build(BuildContext context) {
    final due = ref.watch(reviewDueProvider(widget.kidId)).valueOrNull ?? false;
    if (_gone || !due) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ParentCard(
        title: reviewCardTitle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Một đánh giá trên App Store / Google Play giúp nhiều ba mẹ khác '
              'tìm thấy ChipChip cho bé.',
              style:
                  TextStyle(fontSize: 15, color: AppColors.text, height: 1.35),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ParentButton(label: 'Để sau', onTap: _later),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ParentButton(
                      label: 'Đánh giá', primary: true, onTap: _rate),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
