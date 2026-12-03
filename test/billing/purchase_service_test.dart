import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/billing/entitlement_sync.dart';
import 'package:funedu/billing/purchase_service.dart';
import 'package:funedu/billing/unlock_store.dart';
import 'package:funedu/data/app_database.dart';
import 'package:funedu/online/api_client.dart';
import 'package:funedu/online/auth/identity_providers.dart';
import 'package:funedu/online/auth/session_controller.dart';
import 'package:funedu/online/auth/token_store.dart';
import 'package:funedu/online/online_config.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:in_app_purchase/in_app_purchase.dart' show PurchaseStatus;

import '../online/online_fakes.dart';

class FakeGateway implements StoreGateway {
  final controller = StreamController<List<StorePurchase>>.broadcast();
  bool available = true;
  @override
  bool restoreOnStart = false;
  final completed = <StorePurchase>[];
  final bought = <String>[];
  int restores = 0;

  @override
  Future<bool> isAvailable() async => available;
  @override
  Future<String?> price(String productId) async => available ? '149.000 ₫' : null;
  @override
  Stream<List<StorePurchase>> get purchases => controller.stream;
  @override
  Future<void> buy(String productId) async => bought.add(productId);
  @override
  Future<void> restore() async => restores++;
  @override
  Future<void> complete(StorePurchase p) async => completed.add(p);
}

StorePurchase _ios(StorePurchaseStatus status, {bool complete = true}) => StorePurchase(
      productId: 'funedu_unlock_lifetime',
      status: status,
      platform: 'ios',
      transactionId: '2000001',
      originalTransactionId: '1000001',
      pendingComplete: complete,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late MemoryTokenStore tokens;
  late FakeGateway gateway;
  late List<http.Request> requests;
  late http.Response Function(http.Request) server;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    tokens = MemoryTokenStore();
    gateway = FakeGateway();
    requests = [];
    server = (req) => switch (req.url.path) {
          '/api/v1/purchases' => jsonResponse({'entitlements': ['lifetime']}),
          '/api/v1/me' => jsonResponse(
              {'familyId': 'fam-1', 'provider': 'google', 'entitlements': ['lifetime']}),
          _ => fakeServer(req),
        };
  });

  ProviderContainer container() {
    final c = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(db),
      onlineConfigProvider.overrideWithValue(const OnlineConfig(apiUrl: 'https://api.test')),
      httpClientProvider.overrideWithValue(MockClient((req) async {
        requests.add(req);
        return server(req);
      })),
      tokenStoreProvider.overrideWithValue(tokens),
      identityProvidersProvider.overrideWithValue(FakeIds()),
      storeGatewayProvider.overrideWithValue(gateway),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

  void signedIn() => tokens.session = const StoredSession(
      accessToken: 'a1', refreshToken: 'r1', familyId: 'fam-1', provider: 'google');

  test('a purchase unlocks this device and completes it once', () async {
    final c = container();
    await c.read(purchaseServiceProvider).start();
    gateway.controller.add([_ios(StorePurchaseStatus.purchased)]);
    await settle();
    expect((await UnlockStore(db).read()).sources, {UnlockSource.store});
    expect(gateway.completed, hasLength(1));
  });

  test('signed out: nothing is sent; the purchase waits', () async {
    final c = container();
    await c.read(purchaseServiceProvider).start();
    gateway.controller.add([_ios(StorePurchaseStatus.purchased)]);
    await settle();
    expect(requests, isEmpty);
    final pending = await UnlockStore(db).pending();
    expect(pending.single['purchaseKey'], '1000001');
  });

  test('signed in: sent to the server, the family is unlocked', () async {
    signedIn();
    final c = container();
    await c.read(sessionProvider.future);
    await c.read(purchaseServiceProvider).start();
    gateway.controller.add([_ios(StorePurchaseStatus.restored)]);
    await settle();
    final post = requests.singleWhere((r) => r.url.path == '/api/v1/purchases');
    expect(jsonDecode(post.body), {
      'platform': 'ios',
      'productId': 'funedu_unlock_lifetime',
      'transactionId': '2000001',
      'originalTransactionId': '1000001',
    });
    expect((await UnlockStore(db).read()).sources,
        {UnlockSource.store, UnlockSource.family});
    expect(await UnlockStore(db).pending(), isEmpty);
  });

  test('server unreachable: still unlocked here, the purchase waits', () async {
    signedIn();
    server = (req) => throw http.ClientException('offline');
    final c = container();
    await c.read(sessionProvider.future);
    await c.read(purchaseServiceProvider).start();
    gateway.controller.add([_ios(StorePurchaseStatus.purchased)]);
    await settle();
    expect((await UnlockStore(db).read()).sources, {UnlockSource.store});
    expect(await UnlockStore(db).pending(), hasLength(1));
  });

  test('cancelled or failed: nothing changes', () async {
    final c = container();
    await c.read(purchaseServiceProvider).start();
    gateway.controller.add([
      _ios(StorePurchaseStatus.canceled, complete: false),
      _ios(StorePurchaseStatus.error),
    ]);
    await settle();
    expect((await UnlockStore(db).read()).unlocked, isFalse);
    expect(await UnlockStore(db).pending(), isEmpty);
  });

  test('signing in later sends what waited and reads the family unlock',
      () async {
    await UnlockStore(db).addPending({
      'purchaseKey': '1000001',
      'platform': 'ios',
      'productId': 'funedu_unlock_lifetime',
      'transactionId': '2000001',
      'originalTransactionId': '1000001',
    });
    final c = container();
    await c.read(sessionProvider.future);
    await c.read(sessionProvider.notifier).signIn('google');
    await settle();
    expect(requests.any((r) => r.url.path == '/api/v1/purchases'), isTrue);
    expect((await UnlockStore(db).read()).sources, contains(UnlockSource.family));
    expect(await UnlockStore(db).pending(), isEmpty);
  });

  test('/me without lifetime drops the family unlock, keeps the store one',
      () async {
    await UnlockStore(db).add(UnlockSource.store);
    await UnlockStore(db).add(UnlockSource.family);
    signedIn();
    server = (req) => req.url.path == '/api/v1/me'
        ? jsonResponse({'familyId': 'fam-1', 'provider': 'google', 'entitlements': []})
        : fakeServer(req);
    final c = container();
    await c.read(sessionProvider.future);
    await c.read(entitlementSyncProvider).refreshFamily();
    expect((await UnlockStore(db).read()).sources, {UnlockSource.store});
  });

  test('signing out drops only the family unlock', () async {
    await UnlockStore(db).add(UnlockSource.store);
    await UnlockStore(db).add(UnlockSource.family);
    signedIn();
    final c = container();
    await c.read(sessionProvider.future);
    await c.read(sessionProvider.notifier).signOut();
    await settle();
    expect((await UnlockStore(db).read()).sources, {UnlockSource.store});
  });

  test('buy, restore, price and availability go to the store', () async {
    final c = container();
    final s = c.read(purchaseServiceProvider);
    expect(await s.available(), isTrue);
    expect(await s.price(), '149.000 ₫');
    await s.buy();
    await s.restore();
    expect(gateway.bought, ['funedu_unlock_lifetime']);
    expect(gateway.restores, 1);
    gateway.available = false;
    expect(await s.available(), isFalse);
  });

  test('app start: listens to the store, sends what waited, reads /me',
      () async {
    await UnlockStore(db).addPending({
      'purchaseKey': '1000001',
      'platform': 'ios',
      'productId': 'funedu_unlock_lifetime',
      'transactionId': '2000001',
      'originalTransactionId': '1000001',
    });
    signedIn();
    final c = container();
    await c.read(sessionProvider.future);
    await c.read(billingStartupProvider.future);
    expect(requests.map((r) => r.url.path),
        containsAll(['/api/v1/purchases', '/api/v1/me']));
    expect(await UnlockStore(db).pending(), isEmpty);
    expect(gateway.controller.hasListener, isTrue);
  });

  test('app start signed out: no request at all', () async {
    final c = container();
    await c.read(billingStartupProvider.future);
    expect(requests, isEmpty);
    expect(gateway.controller.hasListener, isTrue);
  });

  test('Android: a purchase not paid yet is pending, even when "restored"', () {
    expect(storeStatus(PurchaseStatus.restored, androidPaid: false),
        StorePurchaseStatus.pending);
    expect(storeStatus(PurchaseStatus.purchased, androidPaid: false),
        StorePurchaseStatus.pending);
    expect(storeStatus(PurchaseStatus.restored, androidPaid: true),
        StorePurchaseStatus.restored);
    expect(storeStatus(PurchaseStatus.purchased), StorePurchaseStatus.purchased);
    expect(storeStatus(PurchaseStatus.canceled, androidPaid: false),
        StorePurchaseStatus.canceled);
  });

  test('a pending purchase neither unlocks nor completes', () async {
    final c = container();
    await c.read(purchaseServiceProvider).start();
    gateway.controller.add([_ios(StorePurchaseStatus.pending)]);
    await settle();
    expect((await UnlockStore(db).read()).unlocked, isFalse);
    expect(gateway.completed, isEmpty);
  });

  test('Android start: asks the store again quietly for missed purchases',
      () async {
    gateway.restoreOnStart = true;
    final c = container();
    await c.read(billingStartupProvider.future);
    expect(gateway.restores, 1);
  });

  test('iOS start: no restore (it could ask for a sign-in)', () async {
    final c = container();
    await c.read(billingStartupProvider.future);
    expect(gateway.restores, 0);
  });
}
