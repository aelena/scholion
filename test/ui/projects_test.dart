import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/annotation_repository.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/book_files.dart';
import 'package:scholion/data/book_repository.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/design/theme.dart';
import 'package:scholion/features/library/library_controller.dart';
import 'package:scholion/ui/library/book_details.dart';
import 'package:scholion/ui/library/book_list.dart';
import 'package:scholion/ui/library/library_home.dart';

import 'library_harness.dart';
import 'sample_library.dart';

void main() {
  late LibraryController library;

  Future<void> show(
    WidgetTester tester, {
    Size size = desktop,
    Brightness brightness = Brightness.light,
    double pixelRatio = 1,
    double textScale = 1,
    LibraryDatabase? reopened,
  }) async {
    final database =
        reopened ?? (await tester.runAsync(() => LibraryDatabase.open(null)))!;
    for (final book in reopened == null ? sampleLibrary : const <Book>[]) {
      BookRepository(database)
          .add(book, sha256: book.id, localPath: 'books/${book.id}/file');
    }
    AnnotationRepository(database).apply(
      saved: [
        if (reopened == null)
          Annotation.highlight(
            bookId: 'bk_1',
            passage: (
              text: 'Read not to contradict and confute',
              anchor: const PdfAnchor(pageIndex: 203, rects: []),
            ),
            color: HighlightColor.ochre,
            now: DateTime.utc(2026),
          ),
      ],
    );
    library = LibraryController(database, BookFiles(Directory.systemTemp));
    tester.view
      ..devicePixelRatio = pixelRatio
      ..physicalSize = size * pixelRatio;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: appTheme(brightness),
        home: LibraryHome(
          open: () async => library,
          links: () => const Stream.empty(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// A project with two books and a page the user wrote on.
  String fill() {
    final id = library.notes
        .addProject('An essay on attention', bookId: 'bk_6')!
        .id;
    library.notes
      ..setInProject(id, 'bk_1', isIn: true)
      ..edit(
        id,
        body:
            'What we attend to is what we will have lived. Start from James, '
            'then ask with Bacon what reading is for.',
      )
      ..addProject('Reading list for spring', bookId: 'bk_9');
    return id;
  }

  Future<void> press(WidgetTester tester, String word) async {
    await tester.tap(find.text(word).hitTestable().first);
    await tester.pumpAndSettle();
  }

  Finder inList(String text) =>
      find.descendant(of: find.byType(BookList), matching: find.text(text));
  Finder inDetails(String text) =>
      find.descendant(of: find.byType(BookDetails), matching: find.text(text));
  Finder choice(String text) => find.textContaining(text, findRichText: true);

  testWidgets('a book goes into a new project and out again', (tester) async {
    await show(tester);
    await tester.tap(inList('Ethica'));
    await tester.pumpAndSettle();
    await press(tester, 'more');
    await press(tester, 'projects');
    await tester.enterText(find.byType(TextField).last, 'Substance');
    await tester.pumpAndSettle();
    await press(tester, 'new project “Substance”');
    expect(find.text('added'), findsOneWidget);
    await press(tester, 'done');
    expect(inDetails('in Substance'), findsOneWidget);

    await press(tester, 'Substance');
    expect(find.text('one book'), findsOneWidget);
    await press(tester, 'more');
    await press(tester, 'projects');
    await tester.tap(choice('Substance').last);
    await tester.pumpAndSettle();
    expect(library.notes.projects.single.books, isEmpty);
    await press(tester, 'done');
    // The project stays, and so does the book.
    expect(find.text('No books in this project yet.'), findsOneWidget);
    await press(tester, 'show all');
    expect(find.text('nine books'), findsOneWidget);
  }, variant: onWindows);

  testWidgets('the column starts a project, and asks for its books', (
    tester,
  ) async {
    await show(tester);
    expect(find.text('projects'), findsOneWidget);
    await press(tester, 'new');
    await press(tester, 'create');
    expect(find.text('A project needs a name.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Substance');
    await press(tester, 'create');
    await tester.tap(choice('Ethica').last);
    await tester.pumpAndSettle();
    await press(tester, 'done');
    // Chosen in the column, with its book beside it.
    expect(find.text('Substance'), findsOneWidget);
    expect(find.text('one book'), findsOneWidget);
    expect(inDetails('in Substance'), findsOneWidget);
  }, variant: onWindows);

  testWidgets('a phone starts a project from its filters', (tester) async {
    await show(tester, size: phone);
    await press(tester, 'filter');
    await press(tester, 'new');
    await tester.enterText(find.byType(TextField).last, 'Substance');
    await press(tester, 'create');
    await press(tester, 'done');
    expect(find.text('Substance'), findsOneWidget);
    expect(find.text('No books in this project yet.'), findsOneWidget);
  }, variant: onAndroid);

  testWidgets('a name that was only typed is kept', (tester) async {
    await show(tester);
    await press(tester, 'more');
    await press(tester, 'projects');
    await tester.enterText(find.byType(TextField).last, 'Substance');
    await tester.pumpAndSettle();
    await press(tester, 'done');
    expect(find.text('Substance'), findsOneWidget);
    expect(library.notes.projects.single.books, hasLength(1));

    // Even when it is the beginning of another name, but not when it was only
    // typed to find that one.
    Future<void> type(String name, {required bool isSearch}) async {
      await press(tester, 'more');
      await press(tester, 'projects');
      await tester.enterText(find.byType(TextField).last, name);
      await tester.pumpAndSettle();
      if (isSearch) await tester.tap(choice('Substance').last);
      await tester.pumpAndSettle();
      await press(tester, 'done');
    }

    await type('Sub', isSearch: true);
    expect(library.notes.projects, hasLength(1));
    await type('Sub', isSearch: false);
    expect(library.notes.projects.map((it) => it.title), ['Sub', 'Substance']);
  }, variant: onWindows);

  testWidgets('a quote on a project does not make it a notepad', (
    tester,
  ) async {
    await show(tester);
    final id = library.notes.addProject('Substance', bookId: 'bk_1')!.id;
    final session = library.read(
      library.books.firstWhere((book) => book.id == 'bk_1'),
    )!;
    final mark = session.annotations.all.single;
    expect(library.notes.cite(id, mark), isTrue);
    expect(library.notes.notepadOf(mark), isNull);
  }, variant: onWindows);

  testWidgets('projects are there after a restart', (tester) async {
    final folder = Directory.systemTemp.createTempSync('scholion');
    addTearDown(() => folder.deleteSync(recursive: true));
    Future<LibraryDatabase> open() async => (await tester.runAsync(
      () => LibraryDatabase.open('${folder.path}/library.db'),
    ))!;
    final database = await open();
    BookRepository(database)
        .add(sampleLibrary.first, sha256: 'x', localPath: 'books/bk_1/file');
    LibraryController(database, BookFiles(folder))
      ..notes.addProject('Substance', bookId: 'bk_1')
      ..dispose();
    await show(tester, reopened: await open());
    expect(find.text('Substance'), findsOneWidget);
    expect(inDetails('in Substance'), findsOneWidget);
    // Lets go of the file before the folder is deleted.
    await tester.pumpWidget(const SizedBox());
  }, variant: onWindows);

  testWidgets('Enter names a project, and never makes it twice', (
    tester,
  ) async {
    await show(tester);
    await press(tester, 'more');
    await press(tester, 'projects');
    for (final name in ['Substance', 'substance']) {
      await tester.enterText(find.byType(TextField).last, name);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }
    expect(library.notes.projects.single.title, 'Substance');
    expect(library.notes.projects.single.books, hasLength(1));
  }, variant: onWindows);

  testWidgets('several books are chosen for a project', (tester) async {
    await show(tester);
    final id = fill();
    await tester.pumpAndSettle();
    await press(tester, 'An essay on attention');
    expect(find.text('two books'), findsOneWidget);
    await press(tester, 'choose books');
    expect(find.text('added'), findsNWidgets(2));
    await tester.enterText(find.byType(TextField).last, 'gracian');
    await tester.pumpAndSettle();
    await tester.tap(choice('Oráculo').last);
    await tester.pumpAndSettle();
    await press(tester, 'done');
    expect(find.text('three books'), findsOneWidget);
    expect(library.notes.byId(id)!.books, ['bk_6', 'bk_1', 'bk_3']);
  }, variant: onWindows);

  testWidgets('its page shows its books, and can be deleted', (tester) async {
    await show(tester);
    fill();
    await tester.pumpAndSettle();
    await press(tester, 'An essay on attention');
    await press(tester, 'open page');
    expect(find.text('The Principles of Psychology'), findsOneWidget);
    expect(find.text('one highlight'), findsOneWidget);
    await press(tester, 'delete note');
    expect(find.text('Note deleted.'), findsOneWidget);
    await press(tester, 'library');
    // All books again, because the chosen project is gone.
    expect(find.text('nine books'), findsOneWidget);
    expect(find.text('An essay on attention'), findsNothing);
    // Lets the time to undo pass.
    await tester.pump(const Duration(seconds: 20));
  }, variant: onWindows);

  testWidgets('a deleted book leaves its project', (tester) async {
    await show(tester);
    final id = fill();
    library.delete(library.books.firstWhere((book) => book.id == 'bk_1'));
    await tester.pumpAndSettle();
    expect(library.notes.byId(id)!.books, ['bk_6']);
  }, variant: onWindows);

  // Any overflow fails the test by itself.
  for (final size in [desktop, tablet, phone]) {
    testWidgets('fits $size at double text size', (tester) async {
      await show(tester, size: size, textScale: 2);
      final id = fill();
      await tester.pumpAndSettle();
      if (find.text('filter').evaluate().isNotEmpty) {
        await press(tester, 'filter');
      }
      await press(tester, 'An essay on attention');
      await press(tester, 'choose books');
      expect(find.text('added'), findsWidgets);
      await press(tester, 'done');
      await press(tester, 'open page');
      expect(library.notes.byId(id), isNotNull);
    }, variant: onAndroid);
  }

  for (final brightness in Brightness.values) {
    final theme = brightness.name;
    Future<void> matches(String name) => expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/project_${name}_$theme.png'),
    );

    testWidgets('looks right, wide, $theme', (tester) async {
      await show(tester, brightness: brightness, pixelRatio: 2);
      fill();
      await tester.pumpAndSettle();
      await press(tester, 'An essay on attention');
      await matches('books_wide');
      await press(tester, 'choose books');
      await matches('choose_wide');
      await press(tester, 'done');
      await press(tester, 'open page');
      await matches('page_wide');
    }, variant: onWindows);

    testWidgets('looks right, phone, $theme', (tester) async {
      await show(tester, size: phone, brightness: brightness, pixelRatio: 2);
      fill();
      await tester.pumpAndSettle();
      await press(tester, 'filter');
      await press(tester, 'An essay on attention');
      await matches('books_phone');
      await press(tester, 'open page');
      await matches('page_phone');
    }, variant: onAndroid);
  }
}
