import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/ink.dart';
import 'package:scholion/features/export/pdf_export.dart';

import '../reader/locked_pdf.dart';
import '../reader/placed_pdf.dart';

const _colors = (
  marks: {
    HighlightColor.ochre: Color(0xFFE3C77A),
    HighlightColor.sage: Color(0xFFB5C4A1),
    HighlightColor.slate: Color(0xFFAEBCCB),
    HighlightColor.rose: Color(0xFFDCB3AA),
  },
  pens: {
    PenColor.ink: Color(0xFF2F4560),
    PenColor.slate: Color(0xFF2C6FB0),
    PenColor.sage: Color(0xFF47713A),
    PenColor.ochre: Color(0xFF96610A),
    PenColor.rose: Color(0xFFB03A3A),
  },
);

void main() {
  late Directory folder;
  setUp(() {
    folder = Directory.systemTemp.createTempSync('scholion');
    Pdfrx.cacheDirectoryPath = folder.path;
  });
  tearDown(() => folder.deleteSync(recursive: true));

  File write(String name, Uint8List bytes) =>
      File('${folder.path}/$name')..writeAsBytesSync(bytes);

  final now = DateTime.utc(2026, 12, 27);

  Annotation highlight(List<Rect> rects, {int pageIndex = 0, String? note}) =>
      Annotation.highlight(
        bookId: 'bk_1',
        passage: (
          text: 'to be tasted',
          anchor: PdfAnchor(pageIndex: pageIndex, rects: rects),
        ),
        color: HighlightColor.ochre,
        now: now,
      ).withNote(note);

  Annotation ink(List<Offset> places) => Annotation.ink(
    bookId: 'bk_1',
    pageIndex: 0,
    strokes: [
      InkStroke(
        width: 0.02,
        points: [
          for (final (index, at) in places.indexed)
            (x: at.dx, y: at.dy, pressure: 0.31, millis: index * 8),
        ],
      ),
    ],
    now: now,
  );

  /// The colour that is seen [x] from the left and [y] from the top, in points.
  Future<Color Function(double x, double y)> look(
    File file, {
    String? password,
  }) async {
    final document = await PdfDocument.openFile(
      file.path,
      passwordProvider: () => password,
    );
    addTearDown(document.dispose);
    final page = document.pages.first;
    final image = (await page.render(
      fullWidth: page.width * 2,
      fullHeight: page.height * 2,
      annotationRenderingMode: PdfAnnotationRenderingMode.annotationAndForms,
    ))!;
    final pixels = Uint8List.fromList(image.pixels);
    final across = image.width;
    image.dispose();
    return (x, y) {
      final at = ((y * 2).round() * across + (x * 2).round()) * 4;
      return Color.fromARGB(255, pixels[at + 2], pixels[at + 1], pixels[at]);
    };
  }

  void expectColor(Color found, Color wanted) {
    expect(found.r, closeTo(wanted.r, 0.04), reason: '$found');
    expect(found.g, closeTo(wanted.g, 0.04), reason: '$found');
    expect(found.b, closeTo(wanted.b, 0.04), reason: '$found');
  }

  for (final page in [
    const PlacedPdf(),
    for (final quarters in [0, 1, 2, 3])
      PlacedPdf(quarters: quarters, isCropped: true),
  ]) {
    test('marks land where they were made, turned ${page.quarters * 90}, '
        'cropped ${page.isCropped}', () async {
      Offset place(double x, double y) {
        final (across, down) = page.stored(x, y);
        return Offset(across, down);
      }

      final bytes = page.build();
      final source = write('book.pdf', bytes);
      final target = File('${folder.path}/copy.pdf');
      final leftOut = await exportPdf(
        source: source,
        target: target,
        marks: [
          highlight([
            Rect.fromPoints(place(40, 250), place(140, 270)),
          ], note: 'Čapek: “see”\nalso 本'),
          ink([place(200, 300), place(250, 300), place(300, 300)]),
          // One dot.
          ink([place(100, 400)]),
        ],
        colors: _colors,
      );
      expect(leftOut, 0);
      expect(
        sha256.convert(source.readAsBytesSync()),
        sha256.convert(bytes),
        reason: 'the book itself must never change',
      );
      final seen = await look(target);
      expectColor(seen(90, 260), _colors.marks[HighlightColor.ochre]!);
      expectColor(seen(250, 300), _colors.pens[PenColor.ink]!);
      expectColor(seen(202, 300), _colors.pens[PenColor.ink]!);
      expectColor(seen(100, 400), _colors.pens[PenColor.ink]!);
      for (final (x, y) in [(90.0, 240.0), (250.0, 310.0), (320.0, 300.0)]) {
        expectColor(seen(x, y), const Color(0xFFFFFFFF));
      }
      final keep = Platform.environment['KEEP_EXPORTS'];
      if (keep != null) {
        target.copySync('$keep/${page.quarters}_${page.isCropped}.pdf');
      }
    });
  }

  test('each stroke keeps its colour and width', () async {
    final source = write('book.pdf', const PlacedPdf().build());
    final target = File('${folder.path}/copy.pdf');
    Offset place(double x, double y) {
      final (across, down) = const PlacedPdf().stored(x, y);
      return Offset(across, down);
    }

    InkStroke stroke(double y, PenColor color, double width) => InkStroke(
      points: [
        for (final x in [200.0, 250.0, 300.0])
          (x: place(x, y).dx, y: place(x, y).dy, pressure: 0.5, millis: 0),
      ],
      color: color.name,
      width: width,
    );
    final drawn = Annotation.ink(
      bookId: 'bk_1',
      pageIndex: 0,
      strokes: [
        stroke(300, PenColor.rose, Pen.thickest),
        stroke(330, PenColor.slate, InkStroke.normalWidth),
      ],
      now: now,
    );
    await exportPdf(
      source: source,
      target: target,
      marks: [drawn],
      colors: _colors,
    );
    final seen = await look(target);
    expectColor(seen(250, 300), _colors.pens[PenColor.rose]!);
    expectColor(seen(250, 302), _colors.pens[PenColor.rose]!);
    expectColor(seen(250, 330), _colors.pens[PenColor.slate]!);
    expectColor(seen(250, 332.5), const Color(0xFFFFFFFF));
  });

  test('what cannot be placed is counted', () async {
    final source = write('book.pdf', const PlacedPdf().build());
    final leftOut = await exportPdf(
      source: source,
      target: File('${folder.path}/copy.pdf'),
      marks: [
        highlight([const Rect.fromLTWH(0.1, 0.1, 0.2, 0.02)], pageIndex: 7),
        Annotation(
          id: 'ann_1',
          bookId: 'bk_1',
          kind: AnnotationKind.ink,
          anchorJson: '',
          anchor: const PdfAnchor(pageIndex: 0, rects: [Rect.zero]),
          ink: Uint8List.fromList([1, 2, 3]),
          createdAt: '',
        ),
        const Annotation(
          id: 'ann_2',
          bookId: 'bk_1',
          kind: AnnotationKind.highlight,
          anchorJson: '{"type": "later"}',
          createdAt: '',
        ),
      ],
      colors: _colors,
    );
    expect(leftOut, 3);
  });

  test('a protected book asks for its password and stays protected', () async {
    final source = write('book.pdf', lockedPdf);
    final target = File('${folder.path}/copy.pdf');
    final marks = [
      highlight([const Rect.fromLTWH(0.1, 0.1, 0.5, 0.1)]),
    ];
    await expectLater(
      exportPdf(
        source: source,
        target: target,
        marks: marks,
        colors: _colors,
        askPassword: () async => null,
      ),
      throwsA(isA<ExportCancelled>()),
    );
    expect(target.existsSync(), isFalse);
    final answers = ['wrong', 'bacon'].iterator;
    await exportPdf(
      source: source,
      target: target,
      marks: marks,
      colors: _colors,
      askPassword: () async => (answers..moveNext()).current,
    );
    await expectLater(
      PdfDocument.openFile(target.path),
      throwsA(isA<PdfException>()),
    );
    final seen = await look(target, password: 'bacon');
    expectColor(seen(100, 80), _colors.marks[HighlightColor.ochre]!);
  });
}
