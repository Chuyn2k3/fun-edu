import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/app_database.dart';

/// Where the lifetime unlock came from: a purchase on this device's store
/// account, or the family's account (verified by the FunEdu server).
enum UnlockSource { store, family }

class UnlockState {
  const UnlockState(this.sources);

  static const locked = UnlockState({});

  final Set<UnlockSource> sources;

  bool get unlocked => sources.isNotEmpty;
}

/// `app_settings` keys; kept when kid data is wiped and on sign-out (only
/// `family` goes then): a purchase belongs to the device / store account.
const unlockSourceKey = 'unlock.source';
const unlockPendingKey = 'unlock.pending';

/// The unlock and the purchases still to send to the server.
class UnlockStore {
  UnlockStore(this._db);

  final AppDatabase _db;

  Future<String?> _get(String key) async =>
      (await (_db.select(_db.appSettings)..where((t) => t.key.equals(key)))
              .getSingleOrNull())
          ?.value;

  Future<void> _set(String key, String? value) async {
    if (value == null) {
      await (_db.delete(_db.appSettings)..where((t) => t.key.equals(key))).go();
      return;
    }
    await _db.into(_db.appSettings).insertOnConflictUpdate(
          AppSettingsCompanion.insert(
              key: key, value: value, updatedAt: Value(DateTime.now())),
        );
  }

  Future<UnlockState> read() async {
    final raw = await _get(unlockSourceKey) ?? '';
    return UnlockState({
      for (final s in UnlockSource.values)
        if (raw.split(',').contains(s.name)) s,
    });
  }

  Future<void> _write(Set<UnlockSource> s) => _set(unlockSourceKey,
      s.isEmpty ? null : [for (final x in s) x.name].join(','));

  Future<void> add(UnlockSource s) async =>
      _write({...(await read()).sources, s});

  Future<void> remove(UnlockSource s) async =>
      _write({...(await read()).sources}..remove(s));

  /// Purchases not yet accepted by the server, oldest first.
  Future<List<Map<String, Object?>>> pending() async {
    final raw = await _get(unlockPendingKey);
    if (raw == null) return const [];
    try {
      return [
        for (final p in jsonDecode(raw) as List)
          Map<String, Object?>.from(p as Map),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Adds [purchase] (with a `purchaseKey`) unless one with that key is kept.
  Future<void> addPending(Map<String, Object?> purchase) async {
    final list = await pending();
    if (list.any((p) => p['purchaseKey'] == purchase['purchaseKey'])) return;
    await _set(unlockPendingKey, jsonEncode([...list, purchase]));
  }

  Future<void> clearPending(String purchaseKey) async {
    final list = [
      for (final p in await pending())
        if (p['purchaseKey'] != purchaseKey) p,
    ];
    await _set(unlockPendingKey, list.isEmpty ? null : jsonEncode(list));
  }
}

final unlockStoreProvider =
    Provider<UnlockStore>((ref) => UnlockStore(ref.watch(databaseProvider)));

/// The lifetime unlock: every screen reads it from here.
class UnlockController extends AsyncNotifier<UnlockState> {
  @override
  Future<UnlockState> build() => ref.watch(unlockStoreProvider).read();

  Future<void> add(UnlockSource s) async {
    await ref.read(unlockStoreProvider).add(s);
    state = AsyncData(await ref.read(unlockStoreProvider).read());
  }

  Future<void> remove(UnlockSource s) async {
    await ref.read(unlockStoreProvider).remove(s);
    state = AsyncData(await ref.read(unlockStoreProvider).read());
  }
}

final unlockProvider =
    AsyncNotifierProvider<UnlockController, UnlockState>(UnlockController.new);

/// Whether the lifetime paywall is active. Temporarily `false` so every
/// lesson and explore island is open for free; build with
/// `--dart-define=BILLING_LOCK=true` to re-enable the paywall.
const bool kBillingLockEnabled =
    bool.fromEnvironment('BILLING_LOCK', defaultValue: false);

/// [kBillingLockEnabled] as a provider so tests can switch modes.
final billingLockEnabledProvider =
    Provider<bool>((ref) => kBillingLockEnabled);

/// Whether the lifetime unlock is on; null while it is still being read.
/// Returns `true` immediately while [billingLockEnabledProvider] is off.
final unlockKnownProvider = Provider<bool?>((ref) {
  if (!ref.watch(billingLockEnabledProvider)) return true;
  return ref.watch(unlockProvider).valueOrNull?.unlocked;
});

/// True once unlocked; false while loading (lessons stay in the free part
/// until the unlock is known).
final isUnlockedProvider =
    Provider<bool>((ref) => ref.watch(unlockKnownProvider) ?? false);
