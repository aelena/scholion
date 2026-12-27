import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:scholion/data/annotation_repository.dart';
import 'package:scholion/data/book_files.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/design/theme.dart';
import 'package:scholion/features/library/library_controller.dart';
import 'package:scholion/ui/library/library_home.dart';
import 'package:scholion/ui/notes/notes_screen.dart';
import 'package:scholion/ui/reader/note_editor.dart';
import 'package:scholion/ui/reader/reader_screen.dart';

import '../test/reader/sample_pdf.dart';

/// Import, read, follow links, leave and come back, in the running app with
/// its real window, database, files and PDF engine. The library is a new one
/// in a temporary folder. `flutter test integration_test -d windows`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('scholion'));
  tearDown(() {
    try {
      folder.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows can hold on to a file for a moment. It is a temporary folder.
    }
  });

  late LibraryDatabase database;
  Future<LibraryController> open() async => LibraryController(
    database = await LibraryDatabase.open('${folder.path}/library.db'),
    BookFiles(folder),
  );

  testWidgets('a PDF is imported, read and resumed', (tester) async {
    /// Waits for something that takes as long as it takes.
    Future<void> until(String what, bool Function() isTrue) async {
      final watch = Stopwatch()..start();
      while (!isTrue()) {
        if (watch.elapsed > const Duration(seconds: 20)) fail('Never: $what');
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> untilShown(String text) =>
        until('"$text"', () => find.text(text).evaluate().isNotEmpty);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(300, 300));
    var isLeft = false;

    /// Brings the words back, which fade after a rest.
    Future<void> wake() async {
      await mouse.moveTo(Offset(isLeft ? 300 : 310, 300));
      isLeft = !isLeft;
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> press(String word) async {
      await wake();
      await tester.tap(find.text(word).first);
      await tester.pump(const Duration(milliseconds: 400));
    }

    final links = StreamController<Uri>.broadcast();
    Future<void> show(LibraryController library) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light),
          home: LibraryHome(
            open: () async => library,
            links: () => links.stream,
          ),
        ),
      );
      await untilShown('The Essays');
    }

    PdfViewerController viewer() =>
        tester.widget<PdfViewer>(find.byType(PdfViewer)).controller!;

    final source = File('${folder.path}/The Essays.pdf')
      ..writeAsBytesSync((await SamplePdf.build()).bytes);
    var library = await open();
    await library.importFiles([source.path]);
    expect(library.books, hasLength(1));
    await show(library);

    await press('read');
    await untilShown('1 / 21');

    // A link in the printed table of contents, and back.
    final page = viewer().layout.pageLayouts.first;
    final scale = page.width / SamplePdf.width;
    await tester.tapAt(
      viewer().documentToGlobal(
        page.topLeft + Offset(100, SamplePdf.linkLine(1)) * scale,
      )!,
    );
    await untilShown('${SamplePdf.pageOf(1)} / 21');
    await press('back to page 1');
    await untilShown('1 / 21');

    // The contents pane.
    await press('contents');
    await press('Of the World');
    await untilShown('12 / 21');
    await press('contents');

    // The scroll bar, up from page 12.
    await wake();
    final bar = tester.getCenter(find.byKey(const ValueKey('scroll bar')));
    await mouse.moveTo(bar);
    await mouse.down(bar);
    for (var step = 0; step < 10; step++) {
      await mouse.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await mouse.up();
    await tester.pump(const Duration(milliseconds: 400));
    var reached = viewer().pageNumber!;
    expect(reached, inInclusiveRange(2, 11));

    // A highlight with a note, made with the mouse.
    await press('contents');
    await press('Of Studies');
    await untilShown('${SamplePdf.pageOf(1)} / 21');
    await press('contents');
    final essay = viewer().layout.pageLayouts[SamplePdf.pageOf(1) - 1];
    Offset onEssay(double x, double top) => viewer().documentToGlobal(
      essay.topLeft + Offset(x, top) * (essay.width / SamplePdf.width),
    )!;
    await mouse.moveTo(onEssay(56, 156));
    await tester.pump(const Duration(seconds: 1));
    await mouse.down(onEssay(56, 156));
    for (var step = 1; step <= 10; step++) {
      await mouse.moveTo(onEssay(56 + step * 14, 156 + step * 2));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await mouse.up();
    await untilShown('note');
    await tester.tap(find.text('note'));
    await until('editor', () => find.byType(NoteEditor).evaluate().isNotEmpty);
    await tester.enterText(find.byType(TextField), 'Weigh and consider');
    await tester.pump(const Duration(milliseconds: 100));

    // The highlight becomes a note of its own, which leads back to the page.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 400));
    await mouse.moveTo(onEssay(80, 156));
    await mouse.down(onEssay(80, 156));
    await mouse.up();
    await untilShown('link');
    await tester.tap(find.text('link'));
    await untilShown('new note');
    await tester.tap(find.text('new note'));
    await untilShown('from the margin');
    await tester.enterText(find.byType(TextField).first, 'On weighing');
    await tester.tap(find.text('The Essays, ${SamplePdf.pageOf(1)}'));
    await until('back', () => find.byType(NotesScreen).evaluate().isEmpty);

    reached = viewer().pageNumber!;

    // The library shows the page, and the app starts there the next time.
    await press('library');
    await until('closed', () => find.byType(ReaderScreen).evaluate().isEmpty);
    final read = library.books.single;
    expect(read.currentPage, reached);
    await press('notes');
    await untilShown('On weighing');
    await press('library');
    await until('left', () => find.byType(NotesScreen).evaluate().isEmpty);
    // Leaving kept what was being written.
    expect((read.highlightCount, read.noteCount), (1, 1));
    await tester.pumpWidget(const SizedBox());
    library = await open();
    await show(library);
    await press('continue');
    await untilShown('$reached / 21');
    await press('notes');
    await untilShown('Weigh and consider');
    // The keys go to the page again.
    await tester.tapAt(const Offset(300, 300));
    await tester.pump(const Duration(milliseconds: 400));

    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await untilShown('21 / 21');

    // A link from outside leads to the highlight, over the open book.
    final book = library.books.single.id;
    final mark = AnnotationRepository(database).ofBook(book).single.id;
    links.add(Uri.parse('scholion://open?book=$book&ann=$mark'));
    await untilShown('${SamplePdf.pageOf(1)} / 21');
    await links.close();
    await mouse.removePointer();
    await tester.pumpWidget(const SizedBox());
  });
}
