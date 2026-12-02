import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/online/auth/identity_providers.dart';

void main() {
  test('Apple gets SHA-256 (hex) of the raw nonce the server receives', () {
    final (raw, hashed) = appleNoncePair(Random(1));
    expect(hashed, sha256.convert(utf8.encode(raw)).toString());
    expect(raw.length, greaterThanOrEqualTo(32));
  });

  test('every sign-in gets a new nonce', () {
    final rng = Random.secure();
    final a = appleNoncePair(rng).$1;
    final b = appleNoncePair(rng).$1;
    expect(a, isNot(b));
  });
}
