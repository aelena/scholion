import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/annotation_repository.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/book_files.dart';
import 'package:scholion/data/book_repository.dart';
import 'package:scholion/data/deep_link.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/design/theme.dart';
import 'package:scholion/features/export/linked_notes_export.dart';
import 'package:scholion/features/library/library_controller.dart';
import 'package:scholion/ui/library/library_home.dart';
import 'package:scholion/ui/reader/reader_screen.dart';

import '../reader/placed_pdf.dart';
import 'library_harness.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    Future<LibraryController> Function() open, {
    Stream<Uri> links = const Stream.empty(),
    Future<String?> Function(List<TextFile> files)? saveNotes,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = desktop;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        home: LibraryHome(
          open: open,
          links: () => links,
          saveNotes: saveNotes ?? (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('an edit is stored, shown and found', (tester) async {
    final database = (await tester.runAsync(() => LibraryDatabase.open(null)))!;
    BookRepository(database).add(
      const Book(
        id: 'bk_1',
        title: 'scan0001',
        authors: [],
        year: null,
        format: BookFormat.pdf,
      ),
      sha256: 'x',
      localPath: 'books/bk_1/file.pdf',
    );
    final library = LibraryController(
      database,
      BookFiles(Directory.systemTemp),
    );
    await show(tester, () async => library);
    await tester.tap(find.text('edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), 'The Essays');
    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();
    // In the list and in the details.
    expect(find.text('The Essays'), findsNWidgets(2));
    expect(BookRepository(database).byId('bk_1')!.title, 'The Essays');
    await tester.enterText(find.byType(TextField), 'essay');
    await tester.pumpAndSettle();
    expect(find.text('one book'), findsOneWidget);
  }, variant: onWindows);

  testWidgets('a search also leads to the notes it found', (tester) async {
    final database = (await tester.runAsync(() => LibraryDatabase.open(null)))!;
    final library = LibraryController(
      database,
      BookFiles(Directory.systemTemp),
    );
    library.notes.add(title: 'On silence');
    library.notes.add(title: 'On speech');
    await show(tester, () async => library);
    await tester.enterText(find.byType(TextField), 'silen');
    await tester.pumpAndSettle();
    await tester.tap(find.text('one note found'));
    await tester.pumpAndSettle();
    expect(find.text('On silence'), findsOneWidget);
    expect(find.text('On speech'), findsNothing);
    await tester.tap(find.text('library'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('notes'));
    await tester.pumpAndSettle();
    expect(find.text('two notes'), findsOneWidget);
  }, variant: onWindows);

  testWidgets('all notes can be exported', (tester) async {
    final database = (await tester.runAsync(() => LibraryDatabase.open(null)))!;
    final library = LibraryController(
      database,
      BookFiles(Directory.systemTemp),
    );
    library.notes.add(title: 'On silence');
    final saved = <TextFile>[];
    await show(
      tester,
      () async => library,
      saveNotes: (files) async {
        saved.addAll(files);
        return 'there';
      },
    );
    await tester.tap(find.text('notes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('export'));
    await tester.pumpAndSettle();
    expect(saved.single.name, 'On silence.md');
    expect(find.text('one note exported to there'), findsOneWidget);
  }, variant: onWindows);

  testWidgets('a link to an unknown book says so, over anything open', (
    tester,
  ) async {
    final database = (await tester.runAsync(() => LibraryDatabase.open(null)))!;
    final library = LibraryController(
      database,
      BookFiles(Directory.systemTemp),
    );
    final links = StreamController<Uri>();
    addTearDown(links.close);
    // Before the library is open.
    final link = Uri.parse('scholion://open?book=bk_${'a' * 26}');
    links.add(link);
    await show(tester, () async => library, links: links.stream);
    expect(find.textContaining('That link leads to'), findsOneWidget);
    await tester.tap(find.text('close'));
    await tester.pumpAndSettle();
    expect(find.textContaining('That link leads to'), findsNothing);
    await tester.tap(find.text('notes'));
    await tester.pumpAndSettle();
    links.add(Uri.parse('https://example.com'));
    await tester.pumpAndSettle();
    expect(find.text('new note'), findsWidgets);
    links.add(link);
    await tester.pumpAndSettle();
    expect(find.textContaining('That link leads to'), findsOneWidget);
  }, variant: onWindows);

  testWidgets('a linked book that is only on the computer can be added', (
    tester,
  ) async {
    final folder = Directory.systemTemp.createTempSync('scholion-test');
    addTearDown(() => folder.deleteSync(recursive: true));
    Pdfrx.cacheDirectoryPath = folder.path;
    final file = File('${folder.path}/The Essays.pdf')
      ..writeAsBytesSync(const PlacedPdf().build());
    final broken = File('${folder.path}/broken.pdf')..writeAsStringSync('no');
    final id = bookIdOf('${sha256.convert(file.readAsBytesSync())}');
    final database = (await tester.runAsync(() => LibraryDatabase.open(null)))!;
    final library = LibraryController(
      database,
      BookFiles(Directory('${folder.path}/library')),
    );
    final links = StreamController<Uri>();
    addTearDown(links.close);
    await show(tester, () async => library, links: links.stream);

    Future<void> waitFor(Finder what) async {
      for (var i = 0; i < 200 && what.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(what, findsOneWidget);
    }

    Future<void> follow(String id, String path) async {
      links.add(Uri.parse('${DeepLink(bookId: id, page: 1, file: path)}'));
      await tester.pump();
    }

    // Nothing is there, so nothing is offered.
    await follow(id, '${folder.path}/gone.pdf');
    await waitFor(find.textContaining('That link leads to'));
    expect(find.text('add and open'), findsNothing);

    await follow(id, broken.path);
    await waitFor(find.text('This book is not here yet: broken.pdf'));
    await tester.tap(find.text('add and open'));
    await waitFor(
      find.text('broken.pdf is not a PDF, EPUB, MOBI or AZW3 file.'),
    );

    // Another book than the link names stays out.
    await follow('bk_${'a' * 26}', file.path);
    await waitFor(find.text('add and open'));
    await tester.tap(find.text('add and open'));
    await waitFor(
      find.text('The Essays.pdf is not the book that link leads to.'),
    );
    expect(library.books, isEmpty);

    await follow(id, file.path);
    await waitFor(find.text('add and open'));
    expect(library.books, isEmpty);
    await tester.tap(find.text('add and open'));
    await waitFor(find.byType(ReaderScreen));
    expect(library.books.single.id, id);
    expect(file.existsSync(), isTrue);
    await tester.pumpWidget(const SizedBox());
  }, variant: onWindows);

  testWidgets('a library that does not open can be tried again', (
    tester,
  ) async {
    var tries = 0;
    await show(tester, () async {
      tries++;
      throw const NewerLibrary();
    });
    expect(find.textContaining('newer version'), findsOneWidget);
    await tester.tap(find.text('try again'));
    await tester.pumpAndSettle();
    expect(tries, 2);
  }, variant: onWindows);

  group('more', () {
    late Directory folder;
    late LibraryController library;
    late LibraryDatabase database;
    final saved = <String, List<int>>{};
    var answer = true;

    Future<void> showBook(
      WidgetTester tester, {
      bool isMarked = true,
      Brightness brightness = Brightness.light,
      Size size = desktop,
      double pixelRatio = 1,
    }) async {
      folder = Directory.systemTemp.createTempSync('scholion');
      addTearDown(() => folder.deleteSync(recursive: true));
      Pdfrx.cacheDirectoryPath = folder.path;
      saved.clear();
      answer = true;
      database = (await tester.runAsync(() => LibraryDatabase.open(null)))!;
      BookRepository(database).add(
        const Book(
          id: 'bk_1',
          title: 'The Essays',
          authors: ['Francis Bacon'],
          year: 1625,
          format: BookFormat.pdf,
        ),
        sha256: 'x',
        localPath: 'books/bk_1/file.pdf',
      );
      File('${folder.path}/books/bk_1/file.pdf')
        ..createSync(recursive: true)
        ..writeAsBytesSync(const PlacedPdf().build());
      if (isMarked) {
        AnnotationRepository(database).apply(
          saved: [
            Annotation.highlight(
              bookId: 'bk_1',
              passage: (
                text: 'to be tasted',
                anchor: const PdfAnchor(
                  pageIndex: 0,
                  rects: [Rect.fromLTWH(0.1, 0.18, 0.2, 0.03)],
                ),
              ),
              color: HighlightColor.ochre,
              now: DateTime.utc(2026),
            ).withNote('Compare with Montaigne.'),
          ],
        );
      }
      library = LibraryController(database, BookFiles(folder));
      tester.view
        ..devicePixelRatio = pixelRatio
        ..physicalSize = size * pixelRatio;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme(brightness),
          home: LibraryHome(
            open: () async => library,
            links: () => const Stream.empty(),
            saveCopy: (file, name, type) async {
              saved['$name $type'] = file.readAsBytesSync();
              return answer;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (size.width < 600) {
        await tester.tap(find.text('The Essays'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('more'));
      await tester.pumpAndSettle();
    }

    Future<void> press(WidgetTester tester, String word) async {
      await tester.tap(find.text(word));
      await tester.pumpAndSettle();
    }

    /// Files and PDFium work outside the test's clock.
    Future<void> waitFor(WidgetTester tester, Finder what) async {
      for (var i = 0; i < 200 && what.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(what, findsOneWidget);
    }

    testWidgets('exports a copy of the PDF', (tester) async {
      await showBook(tester);
      await tester.tap(find.text('export pdf'));
      await waitFor(tester, find.textContaining('Saved.'));
      expect(saved.keys.single, 'The Essays (annotated).pdf application/pdf');
      expect(
        String.fromCharCodes(saved.values.single),
        allOf(startsWith('%PDF'), contains('/Highlight')),
      );
      expect(
        File('${folder.path}/books/bk_1/file.pdf').readAsBytesSync(),
        const PlacedPdf().build(),
      );
    }, variant: onWindows);

    testWidgets('exports notes, and the user can change their mind', (
      tester,
    ) async {
      await showBook(tester);
      answer = false;
      await tester.tap(find.text('export markdown'));
      await tester.pump();
      await waitFor(tester, find.text('export markdown'));
      answer = true;
      await tester.tap(find.text('export markdown'));
      await waitFor(tester, find.text('Saved.'));
      expect(saved.keys.single, 'The Essays (notes).md text/markdown');
      expect(
        utf8.decode(saved.values.single),
        contains('> to be tasted\n\nCompare with Montaigne.'),
      );
    }, variant: onWindows);

    testWidgets('exports the same as JSON', (tester) async {
      await showBook(tester);
      await tester.tap(find.text('export json'));
      await waitFor(tester, find.text('Saved.'));
      expect(saved.keys.single, 'The Essays (notes).json application/json');
      final all = jsonDecode(utf8.decode(saved.values.single)) as Map;
      final marks = (all['annotations'] as List).cast<Map<String, Object?>>();
      expect([
        for (final mark in marks) (mark['text'], mark['note']),
      ], contains(('to be tasted', 'Compare with Montaigne.')));
    }, variant: onWindows);

    testWidgets('a failed export says so', (tester) async {
      await showBook(tester);
      File('${folder.path}/books/bk_1/file.pdf').writeAsStringSync('broken');
      await tester.tap(find.text('export pdf'));
      await waitFor(tester, find.textContaining('could not be made'));
      expect(saved, isEmpty);
    }, variant: onWindows);

    testWidgets('says how much is deleted, and waits for a yes', (
      tester,
    ) async {
      await showBook(tester);
      await press(tester, 'delete everywhere');
      expect(find.textContaining('The one thing you marked'), findsOneWidget);
      await press(tester, 'keep it');
      expect(library.books, hasLength(1));
      await press(tester, 'delete everywhere');
      await press(tester, 'delete everywhere');
      expect(library.books, isEmpty);
      expect(find.text('Nothing here yet.'), findsOneWidget);
      expect(folder.listSync(recursive: true).whereType<File>(), isEmpty);
    }, variant: onWindows);

    testWidgets('a deleted book closes its page on a phone', (tester) async {
      await showBook(tester, size: phone);
      await press(tester, 'delete everywhere');
      await press(tester, 'delete everywhere');
      expect(find.text('Nothing here yet.'), findsOneWidget);
    }, variant: onAndroid);

    testWidgets('removing the file keeps what is marked', (tester) async {
      await showBook(tester, size: phone);
      await press(tester, 'remove from this device');
      expect(find.textContaining('the only copy'), findsOneWidget);
      await press(tester, 'remove');
      expect(find.text('import again'), findsOneWidget);
      expect(find.text('to be tasted'), findsOneWidget);
    }, variant: onAndroid);

    testWidgets('there is nothing to export from an unmarked book', (
      tester,
    ) async {
      await showBook(tester, isMarked: false);
      expect(find.textContaining('export'), findsNothing);
      expect(find.text('delete everywhere'), findsOneWidget);
    }, variant: onWindows);

    for (final brightness in Brightness.values) {
      for (final (name, size, on) in [
        ('wide', desktop, onWindows),
        ('phone', phone, onAndroid),
      ]) {
        testWidgets('looks right, $name, ${brightness.name}', (tester) async {
          await showBook(
            tester,
            brightness: brightness,
            size: size,
            pixelRatio: 2,
          );
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/more_${name}_${brightness.name}.png'),
          );
          await press(tester, 'delete everywhere');
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/delete_${name}_${brightness.name}.png'),
          );
        }, variant: on);
      }
    }
  });
}
