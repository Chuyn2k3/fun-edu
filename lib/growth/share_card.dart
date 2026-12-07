import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../collection/collection_model.dart';
import '../collection/notebook.dart';
import '../features/collection/notebook_section.dart' show NotebookInkPainter;
import '../features/writing/ruled_paper.dart';
import '../parent/parent_gate_route.dart';
import '../ui/assets.dart';
import '../ui/theme/depth.dart';
import '../ui/theme/tokens.dart';
import '../ui/widgets/pressable.dart';

/// Logical size of the share card; it is drawn at [shareCardPixelRatio] into
/// a 1080×1350 (4:5) picture that social feeds show without cropping.
const shareCardSize = Size(360, 450);
const shareCardPixelRatio = 3.0;

/// The line under the picture in the share sheet.
const shareCaption = 'Bé học chữ, học số mỗi ngày cùng ChipChip – '
    'có trên App Store & Google Play.';

/// What a parent can show off: an unlocked certificate or one notebook page.
sealed class ShareSubject {
  const ShareSubject({required this.kidName, required this.date});

  /// The kid's nickname from the app (never a real full name or photo).
  final String kidName;
  final DateTime date;

  String get fileName;

  /// Pictures the card draws; preloaded before the off-screen render.
  List<String> get images => const [AppImages.chipJoy];

  /// "Bé Na", or just "Bé" when the kid has no nickname.
  String get kidTitle {
    final name = kidName.trim();
    return name.isEmpty || name == 'Bé' ? 'Bé' : 'Bé $name';
  }
}

class CertificateShare extends ShareSubject {
  const CertificateShare({
    required this.certificate,
    required super.kidName,
    required super.date,
  });

  final LearningCertificate certificate;

  @override
  String get fileName => 'chipchip-giay-khen-${certificate.id}.png';

  @override
  List<String> get images => [AppImages.chipJoy, certificate.image];
}

class NotebookShare extends ShareSubject {
  NotebookShare({required this.page, required super.kidName})
      : super(date: page.writtenAt);

  final NotebookPage page;

  @override
  String get fileName => 'chipchip-vo-${page.glyph?.id ?? 'trang'}.png';
}

String _date(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// The picture parents share. Fixed size, fixed text scale: it is an image,
/// not a screen. Pictures come from [images] when preloaded (off-screen
/// render), else from the asset bundle.
class ShareCard extends StatelessWidget {
  const ShareCard({super.key, required this.subject, this.images = const {}});

  final ShareSubject subject;
  final Map<String, ui.Image> images;

  Widget _image(String path, double size) {
    final img = images[path];
    return img != null
        ? RawImage(image: img, width: size, height: size, fit: BoxFit.contain)
        : Image.asset(path, width: size, height: size, fit: BoxFit.contain);
  }

  @override
  Widget build(BuildContext context) {
    final s = subject;
    final headline = switch (s) {
      CertificateShare() => 'vừa nhận giấy khen!',
      NotebookShare(:final page) => page.glyph == null
          ? 'vừa tự tay viết chữ!'
          : 'vừa tự tay viết ${page.glyph!.label}!',
    };
    return MediaQuery(
      data: const MediaQueryData(
          size: shareCardSize, textScaler: TextScaler.noScaling),
      child: DefaultTextStyle(
        style: const TextStyle(
          fontFamily: 'Nunito',
          color: AppColors.text,
          decoration: TextDecoration.none,
          fontWeight: FontWeight.w800,
        ),
        child: SizedBox.fromSize(
          size: shareCardSize,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [CollectionColors.goldHalo, AppColors.background],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      s.kidTitle,
                      key: const ValueKey('share-card-name'),
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                  Text(
                    headline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: AppColors.primaryOnTint,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: raisedDecoration(radius: AppRadii.tile),
                      child: switch (s) {
                        CertificateShare(:final certificate) =>
                          _CertificateBody(
                              cert: certificate,
                              badge: _image(certificate.image, 72)),
                        NotebookShare(:final page) => _NotebookBody(page: page),
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Ngày ${_date(s.date)}',
                    style: const TextStyle(
                        fontSize: 13, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    key: const ValueKey('share-card-footer'),
                    padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                    child: Row(
                      children: [
                        _image(AppImages.chipJoy, 44),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Học cùng ChipChip',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                'Có trên App Store & Google Play',
                                style: TextStyle(
                                    fontSize: 12.5, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CertificateBody extends StatelessWidget {
  const _CertificateBody({required this.cert, required this.badge});

  final LearningCertificate cert;
  final Widget badge;

  @override
  Widget build(BuildContext context) {
    // Scale down rather than clip if a long citation does not fit.
    return LayoutBuilder(
      builder: (context, box) => FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: box.maxWidth,
          child: _column(),
        ),
      ),
    );
  }

  Widget _column() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'GIẤY KHEN',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 6),
        badge,
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: CollectionColors.goldFill,
            borderRadius: BorderRadius.circular(AppRadii.pill),
            border: Border.all(color: cert.accentColor, width: 1.5),
          ),
          child: Text(
            cert.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: cert.accentColor,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          cert.citation,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 14, height: 1.35),
        ),
      ],
    );
  }
}

class _NotebookBody extends StatelessWidget {
  const _NotebookBody({required this.page});

  final NotebookPage page;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.tile - 6),
                child: ColoredBox(
                  color: AppColors.card,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RuledPaper(ruling: page.glyph?.ruling),
                      CustomPaint(painter: NotebookInkPainter(page.strokes)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          page.mistakes == 0 ? 'Viết đúng hết các nét!' : 'Bé tự tay viết đó!',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
        ),
      ],
    );
  }
}

/// Decodes the bundled pictures a card needs.
Future<Map<String, ui.Image>> loadShareImages(Iterable<String> paths) async {
  final out = <String, ui.Image>{};
  for (final p in paths.toSet()) {
    final data = await rootBundle.load(p);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    out[p] = (await codec.getNextFrame()).image;
  }
  return out;
}

/// Lays out and paints [child] in its own render tree (nothing on screen) and
/// returns it as PNG bytes.
Future<Uint8List> renderWidgetToPng(
  Widget child, {
  required Size size,
  double pixelRatio = shareCardPixelRatio,
}) async {
  final boundary = RenderRepaintBoundary();
  final dispatcher = WidgetsBinding.instance.platformDispatcher;
  final renderView = RenderView(
    view: dispatcher.implicitView ?? dispatcher.views.first,
    child: RenderPositionedBox(alignment: Alignment.center, child: boundary),
    configuration: ViewConfiguration(
      logicalConstraints: BoxConstraints.tight(size),
      physicalConstraints: BoxConstraints.tight(size),
      devicePixelRatio: 1,
    ),
  );
  final pipelineOwner = PipelineOwner()..rootNode = renderView;
  renderView.prepareInitialFrame();
  final focus = FocusManager();
  final buildOwner = BuildOwner(focusManager: focus);
  final root = RenderObjectToWidgetAdapter<RenderBox>(
    container: boundary,
    child: Directionality(textDirection: TextDirection.ltr, child: child),
  ).attachToRenderTree(buildOwner);
  buildOwner.buildScope(root);
  buildOwner.finalizeTree();
  pipelineOwner
    ..flushLayout()
    ..flushCompositingBits()
    ..flushPaint();
  final image = await boundary.toImage(pixelRatio: pixelRatio);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
    focus.dispose();
  }
}

typedef ShareCardRenderer = Future<Uint8List> Function(ShareSubject subject);

Future<Uint8List> renderShareCard(ShareSubject subject) async {
  final images = await loadShareImages(subject.images);
  try {
    return await renderWidgetToPng(
      ShareCard(subject: subject, images: images),
      size: shareCardSize,
    );
  } finally {
    for (final i in images.values) {
      i.dispose();
    }
  }
}

final shareCardRendererProvider =
    Provider<ShareCardRenderer>((_) => renderShareCard);

/// Opens the system share sheet. The app itself sends nothing anywhere.
abstract class ShareGateway {
  Future<void> sharePng(
    Uint8List bytes, {
    required String fileName,
    required String text,
    Rect? origin,
  });
}

class SharePlusGateway implements ShareGateway {
  @override
  Future<void> sharePng(
    Uint8List bytes, {
    required String fileName,
    required String text,
    Rect? origin,
  }) async {
    await Share.shareXFiles(
      [XFile.fromData(bytes, mimeType: 'image/png', name: fileName)],
      fileNameOverrides: [fileName],
      text: text,
      sharePositionOrigin: origin,
    );
  }
}

class NoShareGateway implements ShareGateway {
  @override
  Future<void> sharePng(
    Uint8List bytes, {
    required String fileName,
    required String text,
    Rect? origin,
  }) async {}
}

final shareGatewayProvider = Provider<ShareGateway>((ref) {
  final real = !kIsWeb && Platform.environment['FLUTTER_TEST'] != 'true';
  return real ? SharePlusGateway() : NoShareGateway();
});

/// "Khoe ảnh": parent gate, then the picture goes to the share sheet.
class ShareCardButton extends ConsumerStatefulWidget {
  const ShareCardButton({super.key, required this.subject});

  /// Built at tap time (the notebook reads the nickname then).
  final Future<ShareSubject> Function(WidgetRef ref) subject;

  @override
  ConsumerState<ShareCardButton> createState() => _ShareCardButtonState();
}

class _ShareCardButtonState extends ConsumerState<ShareCardButton> {
  bool _busy = false;

  Future<void> _share() async {
    if (_busy) return;
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    if (!await showParentGate(context) || !mounted) return;
    setState(() => _busy = true);
    try {
      final subject = await widget.subject(ref);
      final bytes = await ref.read(shareCardRendererProvider)(subject);
      await ref.read(shareGatewayProvider).sharePng(
            bytes,
            fileName: subject.fileName,
            text: shareCaption,
            origin: origin,
          );
    } catch (e) {
      debugPrint('share card failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: _busy ? null : _share,
      semanticsLabel: 'Khoe ảnh, dành cho ba mẹ',
      builder: (pressed) => Container(
        key: const ValueKey('share-card-button'),
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: raisedDecoration(pressed: pressed, radius: AppRadii.pill),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_busy)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            else
              const Icon(Icons.share_rounded,
                  size: 22, color: AppColors.primaryOnTint),
            const SizedBox(width: 8),
            const Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Khoe ảnh (ba mẹ)',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: AppColors.primaryOnTint,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
