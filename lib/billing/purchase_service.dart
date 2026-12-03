import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart'
    show PurchaseStateWrapper;
import 'package:in_app_purchase_android/in_app_purchase_android.dart'
    show GooglePlayPurchaseDetails;

import 'entitlement_sync.dart';
import 'free_tier.dart';
import 'unlock_store.dart';

enum StorePurchaseStatus { pending, purchased, restored, canceled, error }

/// A purchase as the store reports it, in the fields the FunEdu server checks.
class StorePurchase {
  const StorePurchase({
    required this.productId,
    required this.status,
    required this.platform,
    required this.transactionId,
    this.originalTransactionId,
    this.purchaseToken,
    this.pendingComplete = false,
  });

  final String productId;
  final StorePurchaseStatus status;

  /// 'ios' or 'android'.
  final String platform;
  final String transactionId;

  /// iOS: the first purchase's id (same across restores), when known.
  final String? originalTransactionId;

  /// Android: the Play purchase token.
  final String? purchaseToken;

  /// The store waits for [StoreGateway.complete] (acknowledge on Android).
  final bool pendingComplete;

  /// One key per purchase (the server's `purchase_key`).
  String get purchaseKey => originalTransactionId ?? purchaseToken ?? transactionId;

  Map<String, Object?> toServer() => {
        'platform': platform,
        'productId': productId,
        'transactionId': transactionId,
        if (originalTransactionId != null)
          'originalTransactionId': originalTransactionId,
        if (purchaseToken != null) 'purchaseToken': purchaseToken,
      };
}

/// The status to act on. Google Play reports a purchase still waiting for
/// payment (cash, slow methods) as purchased/restored too: [androidPaid]
/// false makes it pending — no unlock, no acknowledge.
StorePurchaseStatus storeStatus(PurchaseStatus s, {bool? androidPaid}) {
  final mapped = switch (s) {
    PurchaseStatus.pending => StorePurchaseStatus.pending,
    PurchaseStatus.purchased => StorePurchaseStatus.purchased,
    PurchaseStatus.restored => StorePurchaseStatus.restored,
    PurchaseStatus.canceled => StorePurchaseStatus.canceled,
    PurchaseStatus.error => StorePurchaseStatus.error,
  };
  final paidState = mapped == StorePurchaseStatus.purchased ||
      mapped == StorePurchaseStatus.restored;
  return paidState && androidPaid == false ? StorePurchaseStatus.pending : mapped;
}

/// The device's store (App Store / Google Play); faked in tests.
abstract class StoreGateway {
  /// Ask the store again at app start. Google Play does not re-deliver
  /// purchases the app missed (killed after paying, paid while closed), and
  /// unacknowledged ones are refunded after 3 days; on iOS a restore may
  /// prompt for a sign-in, and StoreKit re-delivers unfinished ones itself.
  bool get restoreOnStart;

  Future<bool> isAvailable();
  Future<String?> price(String productId);
  Stream<List<StorePurchase>> get purchases;
  Future<void> buy(String productId);
  Future<void> restore();
  Future<void> complete(StorePurchase p);
}

/// [StoreGateway] over the `in_app_purchase` plugin. Any plugin failure (no
/// store on the device, tests) reads as "store not available".
class InAppPurchaseGateway implements StoreGateway {
  final Map<String, PurchaseDetails> _details = {};
  ProductDetails? _product;

  InAppPurchase? get _iap {
    try {
      return InAppPurchase.instance;
    } catch (_) {
      return null;
    }
  }

  String get _platform =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  @override
  bool get restoreOnStart => _platform == 'android';

  @override
  Future<bool> isAvailable() async {
    try {
      return await _iap?.isAvailable() ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<ProductDetails?> _productFor(String id) async {
    if (_product?.id == id) return _product;
    try {
      final res = await _iap?.queryProductDetails({id});
      _product = res?.productDetails.where((p) => p.id == id).firstOrNull;
    } catch (_) {
      _product = null;
    }
    return _product;
  }

  @override
  Future<String?> price(String productId) async => (await _productFor(productId))?.price;

  @override
  Stream<List<StorePurchase>> get purchases {
    final iap = _iap;
    if (iap == null) return const Stream.empty();
    try {
      return iap.purchaseStream.map((list) => [for (final d in list) _map(d)]);
    } catch (_) {
      return const Stream.empty();
    }
  }

  StorePurchase _map(PurchaseDetails d) {
    final android = _platform == 'android';
    final token = android ? d.verificationData.serverVerificationData : null;
    final id = d.purchaseID ?? token ?? '';
    final p = StorePurchase(
      productId: d.productID,
      status: storeStatus(
        d.status,
        androidPaid: d is GooglePlayPurchaseDetails
            ? d.billingClientPurchase.purchaseState ==
                PurchaseStateWrapper.purchased
            : null,
      ),
      platform: _platform,
      transactionId: id,
      purchaseToken: token,
      pendingComplete: d.pendingCompletePurchase,
    );
    _details[p.purchaseKey] = d;
    return p;
  }

  @override
  Future<void> buy(String productId) async {
    final product = await _productFor(productId);
    if (product == null) throw StateError('product not available');
    await _iap!.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: product));
  }

  @override
  Future<void> restore() async => _iap?.restorePurchases();

  @override
  Future<void> complete(StorePurchase p) async {
    final d = _details.remove(p.purchaseKey);
    if (d != null) await _iap?.completePurchase(d);
  }
}

/// A device without an App Store / Google Play (desktop, web, the test VM).
class NoStoreGateway implements StoreGateway {
  const NoStoreGateway();
  @override
  bool get restoreOnStart => false;
  @override
  Future<bool> isAvailable() async => false;
  @override
  Future<String?> price(String productId) async => null;
  @override
  Stream<List<StorePurchase>> get purchases => const Stream.empty();
  @override
  Future<void> buy(String productId) async =>
      throw StateError('no store on this device');
  @override
  Future<void> restore() async {}
  @override
  Future<void> complete(StorePurchase p) async {}
}

/// The store plugin only on iOS and Android apps (not under `flutter test`,
/// whose VM has no platform channels).
final storeGatewayProvider = Provider<StoreGateway>((ref) {
  final mobile = !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);
  final underTest = !kIsWeb && Platform.environment['FLUTTER_TEST'] == 'true';
  return mobile && !underTest ? InAppPurchaseGateway() : const NoStoreGateway();
});

/// Buys and restores the lifetime unlock and turns store purchases into the
/// unlock: on this device at once (even signed out or offline), then for the
/// whole family through [EntitlementSync] once a parent is signed in.
class PurchaseService {
  PurchaseService(this._ref);

  final Ref _ref;
  StreamSubscription<List<StorePurchase>>? _sub;

  StoreGateway get _gateway => _ref.read(storeGatewayProvider);

  /// Listens to the store from app start: it also delivers purchases left
  /// unfinished, made on another device, or restored.
  Future<void> start() async {
    if (_sub != null) return;
    _sub = _gateway.purchases.listen(_onPurchases, onError: (Object e) {
      debugPrint('store purchase stream: $e');
    });
  }

  Future<void> _onPurchases(List<StorePurchase> list) async {
    for (final p in list) {
      if (p.productId != lifetimeProductId) continue;
      if (p.status == StorePurchaseStatus.purchased ||
          p.status == StorePurchaseStatus.restored) {
        await _ref.read(unlockProvider.notifier).add(UnlockSource.store);
        await _ref.read(unlockStoreProvider).addPending({
          'purchaseKey': p.purchaseKey,
          ...p.toServer(),
        });
      }
      if (p.pendingComplete && p.status != StorePurchaseStatus.pending) {
        try {
          await _gateway.complete(p);
        } catch (e) {
          debugPrint('completePurchase: $e');
        }
      }
    }
    await _ref.read(entitlementSyncProvider).sendPending();
  }

  Future<bool> available() => _gateway.isAvailable();
  Future<String?> price() => _gateway.price(lifetimeProductId);
  Future<void> buy() => _gateway.buy(lifetimeProductId);
  Future<void> restore() => _gateway.restore();

  void dispose() => _sub?.cancel();
}

final purchaseServiceProvider = Provider<PurchaseService>((ref) {
  final s = PurchaseService(ref);
  ref.onDispose(s.dispose);
  return s;
});

/// Started once by the app: listen to the store (finishes purchases left
/// open), then — only when a parent is signed in — send waiting purchases
/// and read the family unlock.
final billingStartupProvider = FutureProvider<void>((ref) async {
  final service = ref.read(purchaseServiceProvider);
  await service.start();
  if (ref.read(storeGatewayProvider).restoreOnStart) {
    try {
      await service.restore();
    } catch (e) {
      debugPrint('store restore at start: $e');
    }
  }
  final sync = ref.read(entitlementSyncProvider);
  await sync.sendPending();
  await sync.refreshFamily();
});
