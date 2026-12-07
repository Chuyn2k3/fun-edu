import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:funedu/collection/collection_model.dart';
import 'package:funedu/collection/notebook.dart';
import 'package:funedu/growth/share_card.dart';
import 'package:funedu/stroke/geometry.dart';
import 'package:funedu/stroke/glyph.dart';
import 'package:funedu/ui/assets.dart';

const _cert = LearningCertificate(
  id: 'cert_diligent',
  title: 'Bé Chăm Học',
  requirement: 'Học 5 ngày',
  citation: 'Vì đã chăm chỉ học bài cùng Chíp Chíp suốt nhiều ngày liền, '
      'luôn cố gắng viết thật đẹp và đếm thật giỏi.',
  image: AppImages.chipJoy,
  accentColor: Color(0xFF2E7D32),
  current: 5,
  target: 5,
);

NotebookShare _page(String name) => NotebookShare(
      kidName: name,
      page: NotebookPage(
        strokes: const [
          Stroke([Point2(0.5, 0.2), Point2(0.5, 0.8)])
        ],
        mistakes: 0,
        writtenAt: DateTime(2026, 12, 7),
      ),
    );

Future<void> _pumpCard(WidgetTester t, ShareSubject s) async {
  await t.pumpWidget(Directionality(
    textDirection: TextDirection.ltr,
    child: Center(child: ShareCard(subject: s)),
  ));
  await t.pump();
}

void main() {
  test('the title says "Bé" once, with or without a nickname', () {
    expect(_page('Na').kidTitle, 'Bé Na');
    expect(_page('').kidTitle, 'Bé');
    expect(_page('Bé').kidTitle, 'Bé');
  });

  testWidgets(
      'a certificate card shows the nickname, the award and the store line',
      (t) async {
    await _pumpCard(
        t,
        CertificateShare(
            certificate: _cert, kidName: 'Bông', date: DateTime(2026, 12, 7)));
    expect(t.takeException(), isNull);
    expect(find.text('Bé Bông'), findsOneWidget);
    expect(find.text('Bé Chăm Học'), findsOneWidget);
    expect(find.text('Ngày 07/12/2026'), findsOneWidget);
    expect(find.text('Học cùng ChipChip'), findsOneWidget);
    expect(find.text('Có trên App Store & Google Play'), findsOneWidget);
    expect(t.getSize(find.byType(ShareCard)), shareCardSize);
  });

  testWidgets('a notebook card fits a very long nickname', (t) async {
    await _pumpCard(t, _page('Nguyễn Thị Minh Khuê Bống Bang Bé Bỏng'));
    expect(t.takeException(), isNull);
    expect(find.text('Viết đúng hết các nét!'), findsOneWidget);
    expect(find.text('vừa tự tay viết chữ!'), findsOneWidget);
    expect(find.byKey(const ValueKey('share-card-footer')), findsOneWidget);
  });

  testWidgets('the off-screen render is a 1080×1350 PNG', (t) async {
    final bytes = await t.runAsync(() => renderShareCard(CertificateShare(
        certificate: _cert, kidName: 'Bông', date: DateTime(2026, 12, 7))));
    expect(bytes, isNotNull);
    expect(bytes!.sublist(1, 4), Uint8List.fromList('PNG'.codeUnits));
    final img = await t.runAsync(() async {
      final codec = await ui.instantiateImageCodec(bytes);
      return (await codec.getNextFrame()).image;
    });
    expect(img!.width, 1080);
    expect(img.height, 1350);
  });
}
