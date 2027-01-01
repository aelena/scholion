import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/annotation_repository.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/book_repository.dart';
import 'package:scholion/data/ink.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/reading_position.dart';
import 'package:scholion/data/zettel_repository.dart';
import 'package:scholion/design/theme.dart';
import 'package:scholion/features/annotations/annotations_controller.dart';
import 'package:scholion/features/reading/reading_session.dart';
import 'package:scholion/features/zettels/notes_controller.dart';
import 'package:scholion/ui/reader/pdf/pdf_places.dart';
import 'package:scholion/ui/reader/reader_screen.dart';

/// The reader on a real PDF, drawn by the real PDFium.
class ReaderRobot {
  ReaderRobot(this.tester, this.file);

  final WidgetTester tester;
  final File file;

  /// Every place the reader asked to keep.
  final kept = <ReadingPosition>[];

  /// Every address it asked to open.
  final opened = <Uri>[];

  /// What is marked. It lasts for the whole test, like a real library.
  late AnnotationsController annotations;
  late NotesController notes;

  /// The pen as it was kept last.
  Pen? keptPen;

  /// Every linked note it asked to open.
  final openedNotes = <String>[];
  LibraryDatabase? _database;

  Future<LibraryDatabase> get database async {
    if (_database case final database?) return database;
    final database = (await tester.runAsync(() => LibraryDatabase.open(null)))!;
    addTearDown(database.close);
    BookRepository(database).add(book, sha256: 'x', localPath: 'x');
    return _database = database;
  }

  static const book = Book(
    id: 'bk_1',
    title: 'The Essays',
    authors: ['Francis Bacon'],
    year: 1625,
    format: BookFormat.pdf,
  );

  Future<void> open({
    ReadingPosition? start,
    Size size = const Size(1360, 900),
    Brightness brightness = Brightness.light,
    double pixelRatio = 1,
    bool waits = true,
    String? annotationId,
    int? page,
    String? noteId,
    Pen pen = const Pen(),
  }) async {
    tester.view
      ..devicePixelRatio = pixelRatio
      ..physicalSize = size * pixelRatio;
    addTearDown(tester.view.reset);
    Pdfrx.cacheDirectoryPath = Directory.systemTemp.path;
    notes = NotesController(ZettelRepository(await database));
    annotations = AnnotationsController(
      AnnotationRepository(await database),
      book.id,
      onCited: notes.refresh,
    );
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: appTheme(brightness),
        home: ReaderScreen(
          session: ReadingSession(
            book: book,
            file: file,
            annotations: annotations,
            notes: notes,
            annotationId: annotationId,
            page: page,
            start: start,
            onMoved: kept.add,
            pen: pen,
            onPen: (pen) => keptPen = pen,
          ),
          noteId: noteId,
          onOpenAddress: opened.add,
          onOpenNote: (id) async {
            openedNotes.add(id);
            return null;
          },
        ),
      ),
    );
    if (waits) await settle();
  }

  /// PDFium works outside the test's clock, so real time has to pass too.
  Future<void> settle() async {
    final viewer = find.byType(PdfViewer);
    for (var i = 0; i < 200; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
      if (viewer.evaluate().isEmpty) return;
      final controller = tester.widget<PdfViewer>(viewer).controller!;
      if (i > 5 &&
          controller.isReady &&
          controller.pages.every((page) => page.isLoaded) &&
          controller.visibleRenderState.value == PdfVisibleRenderState.ready) {
        return;
      }
    }
    fail('The page was never drawn');
  }

  /// Waits for something that takes PDFium a while, such as a search.
  Future<void> untilShown(String text) async {
    for (var i = 0; i < 100 && find.text(text).evaluate().isEmpty; i++) {
      await settle();
    }
    expect(find.text(text), findsOneWidget);
  }

  PdfViewerController get controller =>
      tester.widget<PdfViewer>(find.byType(PdfViewer)).controller!;

  /// Where a point of a page is on the screen, in PDF points from its top.
  Offset onPage(int page, double x, double top) {
    final rect = controller.layout.pageLayouts[page - 1];
    final scale = rect.width / controller.pages[page - 1].width;
    return controller.documentToGlobal(rect.topLeft + Offset(x, top) * scale)!;
  }

  /// Presses a point of the page. pdfrx first waits for a second press.
  Future<void> pressPage(int page, double x, double top) async {
    await tester.tapAt(onPage(page, x, top));
    await tester.pump(const Duration(milliseconds: 400));
    await settle();
  }

  /// Selects from one point of a page to another with the mouse.
  Future<void> select(int page, Offset from, Offset to) async {
    final start = onPage(page, from.dx, from.dy);
    final end = onPage(page, to.dx, to.dy);
    final mouse = await _mouseAt(start);
    // pdfrx reads the text of a page when the mouse is first over it.
    await settle();
    await mouse.down(start);
    for (var i = 1; i <= 10; i++) {
      await mouse.moveTo(Offset.lerp(start, end, i / 10)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await mouse.up();
    await tester.pump(const Duration(milliseconds: 400));
    await settle();
  }

  /// The words of a page from the first [start] to the [end] after it.
  Future<Passage> passage(int page, String start, String end) async =>
      (await tester.runAsync(() async {
        final loaded = await controller.pages[page - 1].ensureLoaded();
        final text = await loaded.loadStructuredText();
        final from = text.fullText.indexOf(start);
        final to = text.fullText.indexOf(end, from) + end.length;
        return passageOf(
          PdfPageTextRange(pageText: text, start: from, end: to),
          loaded,
        )!;
      }))!;

  /// The one mouse of the test. A second one would have the same device id.
  TestGesture? _mouse;

  Future<TestGesture> _mouseAt(Offset place) async {
    var mouse = _mouse;
    if (mouse == null) {
      mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: place);
      _mouse = mouse;
    }
    await mouse.moveTo(place);
    return mouse;
  }

  /// Moves the mouse, so that the words come back.
  Future<void> wake() async {
    await _mouseAt(const Offset(300, 300));
    await _mouseAt(const Offset(310, 310));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> press(String word) async {
    await wake();
    await tester.tap(find.text(word).first);
    await tester.pump(const Duration(milliseconds: 400));
    await settle();
  }

  /// Holds the scroll bar and moves it by [distance].
  Future<TestGesture> grabScrollBar(double distance) async {
    await wake();
    final bar = tester.getRect(scrollBar);
    final mouse = await _mouseAt(bar.center);
    await mouse.down(bar.center);
    // In steps, as a hand would.
    for (var i = 0; i < 10; i++) {
      await mouse.moveBy(Offset(0, distance / 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await settle();
    return mouse;
  }

  static final scrollBar = find.byKey(const ValueKey('scroll bar'));

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(seconds: 5));
  }
}
