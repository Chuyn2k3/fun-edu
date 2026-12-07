import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/data/app_database.dart';
import 'package:funedu/growth/review_prompt.dart';
import 'package:funedu/profile/kid_repository.dart';

class _FakeReview implements ReviewGateway {
  int asks = 0;
  @override
  Future<void> ask() async => asks++;
}

void main() {
  late AppDatabase db;
  late int kid;
  final now = DateTime(2026, 12, 7, 10);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    kid = await KidRepository(db).addKid(nickname: 'Na', avatar: 'a', age: 5);
  });
  tearDown(() => db.close());

  Future<void> learnOn(List<int> days) async {
    for (final d in days) {
      await db.into(db.lessonCompletions).insert(
            LessonCompletionsCompanion.insert(
              kidId: kid,
              completedAt: DateTime(2026, 12, d, 9),
              starsEarned: 1,
            ),
          );
    }
  }

  group('ReviewPromptStore', () {
    test('due only after 3 learning days', () async {
      final s = ReviewPromptStore(db, now: () => now);
      await learnOn([1, 2]);
      expect(await s.isDue(kid), isFalse);
      await learnOn([3]);
      expect(await s.isDue(kid), isTrue);
    });

    test('"later" hides it for 14 days', () async {
      await learnOn([1, 2, 3]);
      var t = now;
      final s = ReviewPromptStore(db, now: () => t);
      await s.later();
      t = now.add(const Duration(days: 13));
      expect(await s.isDue(kid), isFalse);
      t = now.add(const Duration(days: 14));
      expect(await s.isDue(kid), isTrue);
    });

    test('"rate" counts an ask and hides it for 120 days; at most 3 asks',
        () async {
      await learnOn([1, 2, 3]);
      var t = now;
      final s = ReviewPromptStore(db, now: () => t);
      for (var i = 0; i < 3; i++) {
        expect(await s.isDue(kid), isTrue, reason: 'ask $i');
        await s.rated();
        t = t.add(const Duration(days: 119));
        expect(await s.isDue(kid), isFalse);
        t = t.add(const Duration(days: 1));
      }
      expect(await s.isDue(kid), isFalse);
    });
  });

  group('ReviewCard', () {
    Future<_FakeReview> pump(WidgetTester t) async {
      final review = _FakeReview();
      await t.pumpWidget(ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          reviewGatewayProvider.overrideWithValue(review),
          reviewClockProvider.overrideWithValue(() => now),
        ],
        child: MaterialApp(
          home: Scaffold(body: ReviewCard(kidId: kid)),
        ),
      ));
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      return review;
    }

    testWidgets('hidden before 3 learning days', (t) async {
      await t.runAsync(() => learnOn([1, 2]));
      await pump(t);
      expect(find.text(reviewCardTitle), findsNothing);
    });

    testWidgets('"Đánh giá" asks the store once and hides the card', (t) async {
      await t.runAsync(() => learnOn([1, 2, 3]));
      final review = await pump(t);
      expect(find.text(reviewCardTitle), findsOneWidget);
      final rate = find.text('Đánh giá');
      expect(
          t
              .getSize(
                  find.ancestor(of: rate, matching: find.byType(InkWell)).first)
              .height,
          greaterThanOrEqualTo(48));
      await t.tap(rate);
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      expect(review.asks, 1);
      expect(find.text(reviewCardTitle), findsNothing);
      expect(
          await t
              .runAsync(() => ReviewPromptStore(db, now: () => now).isDue(kid)),
          isFalse);
    });

    testWidgets('"Để sau" hides the card without asking', (t) async {
      await t.runAsync(() => learnOn([1, 2, 3]));
      final review = await pump(t);
      await t.tap(find.text('Để sau'));
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      expect(review.asks, 0);
      expect(find.text(reviewCardTitle), findsNothing);
    });
  });
}
