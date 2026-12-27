import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/book_files.dart';
import 'package:scholion/data/book_repository.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/design/theme.dart';
import 'package:scholion/features/library/library_controller.dart';
import 'package:scholion/ui/library/library_home.dart';

import 'library_harness.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    Future<LibraryController> Function() open,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = desktop;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        home: LibraryHome(open: open),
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
}
