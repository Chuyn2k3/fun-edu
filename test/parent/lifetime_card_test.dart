import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/billing/purchase_service.dart';
import 'package:funedu/billing/unlock_store.dart';
import 'package:funedu/parent/screens/lifetime_card.dart';
import 'package:funedu/parent/screens/privacy_screen.dart';

class _Gateway implements StoreGateway {
  bool available = true;
  @override
  bool get restoreOnStart => false;
  final bought = <String>[];
  int restores = 0;
  @override
  Future<bool> isAvailable() async => available;
  @override
  Future<String?> price(String productId) async => available ? '149.000 ₫' : null;
  @override
  Stream<List<StorePurchase>> get purchases => const Stream.empty();
  @override
  Future<void> buy(String productId) async => bought.add(productId);
  @override
  Future<void> restore() async => restores++;
  @override
  Future<void> complete(StorePurchase p) async {}
}

class _Unlock extends UnlockController {
  _Unlock(this.s);
  final UnlockState s;
  @override
  Future<UnlockState> build() async => s;
}

Future<_Gateway> _pump(WidgetTester t, UnlockState state, {bool available = true}) async {
  final g = _Gateway()..available = available;
  await t.pumpWidget(ProviderScope(
    overrides: [
      storeGatewayProvider.overrideWithValue(g),
      unlockProvider.overrideWith(() => _Unlock(state)),
    ],
    child: const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: LifetimeCard())),
    ),
  ));
  await t.pumpAndSettle();
  return g;
}

void main() {
  testWidgets('locked: buy with the store price, restore, 48 tall', (t) async {
    final g = await _pump(t, UnlockState.locked);
    expect(find.text('ChipChip trọn đời'), findsOneWidget);
    final buy = find.text('Mở khóa trọn đời · 149.000 ₫');
    expect(buy, findsOneWidget);
    for (final label in ['Mở khóa trọn đời · 149.000 ₫', 'Khôi phục giao dịch']) {
      expect(t.getSize(find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first).height,
          greaterThanOrEqualTo(48));
    }
    await t.tap(buy);
    await t.pumpAndSettle();
    expect(g.bought, ['funedu_unlock_lifetime']);
    await t.tap(find.text('Khôi phục giao dịch'));
    await t.pumpAndSettle();
    expect(g.restores, 1);
  });

  testWidgets('no store on this device: buying is off and says why', (t) async {
    final g = await _pump(t, UnlockState.locked, available: false);
    await t.tap(find.text('Mở khóa trọn đời'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(g.bought, isEmpty);
    expect(find.textContaining('Chưa kết nối được'), findsOneWidget);
  });

  testWidgets('unlocked on this device', (t) async {
    await _pump(t, const UnlockState({UnlockSource.store}));
    expect(find.text('Đã mở khóa trọn đời'), findsOneWidget);
    expect(find.text('trên máy này'), findsOneWidget);
    expect(find.textContaining('Mở khóa trọn đời ·'), findsNothing);
  });

  testWidgets('unlocked for the whole family', (t) async {
    await _pump(t, const UnlockState({UnlockSource.store, UnlockSource.family}));
    expect(find.text('cho cả gia đình'), findsOneWidget);
  });

  test('the privacy policy explains in-app purchases', () {
    final section = privacySections.where((s) => s.$1 == 'Mua trong ứng dụng');
    expect(section, hasLength(1));
    final text = section.single.$2.join(' ');
    expect(text, contains('Apple'));
    expect(text, contains('Google'));
    expect(text, contains('máy chủ FunEdu'));
    expect(text, contains('không lưu thông tin thanh toán'));
  });
}
