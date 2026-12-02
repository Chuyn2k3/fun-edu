import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../online/api_client.dart';
import '../online/auth/session_controller.dart';
import '../online/auth/token_store.dart';
import 'unlock_store.dart';

/// Keeps the family unlock in step with the FunEdu server. Does nothing
/// while signed out (guest mode never calls the server).
class EntitlementSync {
  EntitlementSync(this._ref);

  final Ref _ref;

  ApiClient get _api => _ref.read(apiClientProvider);
  UnlockStore get _store => _ref.read(unlockStoreProvider);

  Future<bool> _signedIn() async =>
      (_ref.read(sessionProvider).valueOrNull ??
          await _ref.read(tokenStoreProvider).read()) !=
      null;

  /// Sends the purchases waiting on this device. Accepted (or refused for
  /// good: another family's, not valid) → dropped from the queue; network
  /// or store trouble → kept for next time.
  Future<void> sendPending() async {
    if (!await _signedIn()) return;
    for (final p in await _store.pending()) {
      final key = p['purchaseKey'] as String?;
      if (key == null) continue;
      final body = Map<String, Object?>.from(p)..remove('purchaseKey');
      try {
        final res = await _ref
            .read(sessionProvider.notifier)
            .authorized((t) => _api.post('/api/v1/purchases', body, accessToken: t));
        await _apply(res?['entitlements']);
        await _store.clearPending(key);
      } on ApiException catch (e) {
        if (e.status == 409 || e.status == 422 || e.status == 400) {
          await _store.clearPending(key);
        }
        // 0 (offline), 503, 5xx: keep it.
      } catch (e) {
        debugPrint('send purchase: $e');
      }
    }
  }

  /// Reads `/me`: the family unlock follows its `entitlements`.
  Future<void> refreshFamily() async {
    if (!await _signedIn()) return;
    try {
      final me = await _ref
          .read(sessionProvider.notifier)
          .authorized((t) => _api.get('/api/v1/me', accessToken: t));
      await applyMe(me);
    } on ApiException catch (_) {
      // Offline: keep what we have.
    }
  }

  /// Applies a `/me` answer (also used right after sign-in).
  Future<void> applyMe(Map<String, Object?>? me) async {
    if (me == null || !me.containsKey('entitlements')) return;
    await _apply(me['entitlements']);
  }

  Future<void> _apply(Object? entitlements) async {
    if (entitlements is! List) return;
    final unlock = _ref.read(unlockProvider.notifier);
    if (entitlements.contains('lifetime')) {
      await unlock.add(UnlockSource.family);
    } else {
      await unlock.remove(UnlockSource.family);
    }
  }

  /// Right after a parent signs in: trust `/me`, then send what waited.
  /// Never throws (sign-in must not fail because of it).
  Future<void> afterSignIn(Map<String, Object?>? me) async {
    try {
      await applyMe(me);
      await sendPending();
    } catch (e) {
      debugPrint('entitlements after sign-in failed: ${e.runtimeType}');
    }
  }

  /// Signed out: the family unlock goes; this device's purchase stays.
  Future<void> afterSignOut() =>
      _ref.read(unlockProvider.notifier).remove(UnlockSource.family);
}

final entitlementSyncProvider = Provider<EntitlementSync>(EntitlementSync.new);
