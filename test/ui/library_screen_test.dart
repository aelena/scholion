import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/ui/library/book_details.dart';
import 'package:scholion/ui/library/book_list.dart';

import 'library_harness.dart';
import 'sample_library.dart';

void main() {
  Finder inList(String text) =>
      find.descendant(of: find.byType(BookList), matching: find.text(text));
  Finder inDetails(String text) =>
      find.descendant(of: find.byType(BookDetails), matching: find.text(text));

  testWidgets('selecting a book shows its details', (tester) async {
    await showLibrary(tester, size: desktop);
    expect(inDetails('The Essays'), findsOneWidget);

    await tester.tap(inList('Ethica'));
    await tester.pumpAndSettle();
    expect(inDetails('Ethica'), findsOneWidget);
    expect(inDetails('Deus sive Natura'), findsOneWidget);
    expect(inDetails('The Essays'), findsNothing);
  }, variant: onWindows);

  testWidgets('filters narrow the list and the count', (tester) async {
    await showLibrary(tester, size: desktop);
    await tester.tap(find.text('prudence'));
    await tester.pumpAndSettle();
    expect(inList('The Essays'), findsOneWidget);
    expect(inList('Ethica'), findsNothing);
    expect(find.text('two books'), findsOneWidget);
  }, variant: onWindows);

  testWidgets('search narrows the list, and no match offers a way back', (
    tester,
  ) async {
    await showLibrary(tester, size: desktop);
    await tester.enterText(find.byType(TextField), 'spinoza');
    await tester.pumpAndSettle();
    expect(find.text('one book'), findsOneWidget);
    expect(inDetails('Ethica'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.byType(BookDetails), findsNothing);
    await tester.tap(find.text('show all'));
    await tester.pumpAndSettle();
    expect(find.text('nine books'), findsOneWidget);
  }, variant: onWindows);

  testWidgets('works by keyboard alone', (tester) async {
    await showLibrary(tester, size: desktop);
    // search, import, all, reading
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('four books'), findsOneWidget);
  }, variant: onWindows);

  testWidgets('the phone filters through a sheet', (tester) async {
    await showLibrary(tester, size: phone);
    await tester.tap(find.text('filter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('prudence'));
    await tester.pumpAndSettle();
    expect(find.text('Ethica'), findsNothing);

    await tester.tap(find.text('all books'));
    await tester.pumpAndSettle();
    expect(find.text('Ethica'), findsOneWidget);

    await tester.tap(find.text('filter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('close'));
    await tester.pumpAndSettle();
    expect(find.text('Ethica'), findsOneWidget);
  }, variant: onAndroid);

  Finder field(String label) => find.descendant(
    of: find.bySemanticsLabel(label),
    matching: find.byType(TextField),
  );

  testWidgets('editing hands over every corrected detail', (tester) async {
    Book? saved;
    await showLibrary(tester, size: desktop, onSave: (book) => saved = book);
    await tester.tap(find.text('edit'));
    await tester.pumpAndSettle();

    await tester.enterText(field('title'), ' ');
    await tester.enterText(field('year'), '16th century');
    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();
    expect(find.text('A book needs a title.'), findsOneWidget);
    expect(find.textContaining('Write the year'), findsOneWidget);
    expect(saved, isNull);

    await tester.enterText(field('title'), ' Essays ');
    await tester.enterText(
      field('authors, one on each line'),
      'Bacon, F.\nB\n',
    );
    await tester.enterText(field('year'), '1597');
    await tester.enterText(field('tags, with commas between'), 'a, b,, a');
    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();
    expect(find.text('save'), findsNothing);
    expect(saved!.id, sampleLibrary.first.id);
    expect((saved!.title, saved!.year), ('Essays', 1597));
    expect(saved!.authors, ['Bacon, F.', 'B']);
    expect(saved!.tags, ['a', 'b']);
    expect(saved!.topics, sampleLibrary.first.topics);
  }, variant: onWindows);

  testWidgets('a failed save keeps what was typed', (tester) async {
    await showLibrary(
      tester,
      size: desktop,
      onSave: (_) => throw Exception('full'),
    );
    await tester.tap(find.text('edit'));
    await tester.pumpAndSettle();
    await tester.enterText(field('title'), 'Kept');
    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();
    expect(find.text('Kept'), findsOneWidget);
    expect(find.textContaining('could not be saved'), findsOneWidget);
  }, variant: onWindows);

  testWidgets('the phone shows, edits and searches books', (tester) async {
    await showLibrary(tester, size: phone);
    await tester.tap(find.text('Ethica'));
    await tester.pumpAndSettle();
    expect(find.text('Deus sive Natura'), findsOneWidget);
    await tester.tap(find.text('edit'));
    await tester.pumpAndSettle();
    await tester.enterText(field('title'), 'Ethics');
    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();
    expect(find.text('Ethics'), findsOneWidget);
    await tester.tap(find.text('close'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'spinoza');
    await tester.pumpAndSettle();
    expect(find.text('Ethica'), findsOneWidget);
    expect(find.text('The Essays'), findsNothing);
    await tester.tap(find.text('search'));
    await tester.pumpAndSettle();
    expect(find.text('The Essays'), findsOneWidget);
  }, variant: onAndroid);

  testWidgets('authors are chosen from a list of their own', (tester) async {
    await showLibrary(tester, size: desktop);
    await tester.tap(find.text('choose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Isaac Newton'));
    await tester.pumpAndSettle();
    expect(find.text('one book'), findsOneWidget);
    // In the list, in the details and as the chosen filter.
    expect(find.text('Isaac Newton'), findsNWidgets(3));
  }, variant: onWindows);

  testWidgets('files left out are listed with the reason', (tester) async {
    await showLibrary(tester, size: phone, notice: sampleNotice);
    expect(
      find.text(
        'Twelve books added, one book already here, one file left out.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('see why'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('is damaged', findRichText: true),
      findsOneWidget,
    );
  }, variant: onAndroid);

  testWidgets('an empty library says so', (tester) async {
    await showLibrary(tester, size: phone, books: const []);
    expect(find.text('Nothing here yet.'), findsOneWidget);
  }, variant: onAndroid);

  // Any overflow fails the test by itself.
  for (final size in [
    desktop,
    tablet,
    phone,
    const Size(1024, 768),
    const Size(700, 500),
    const Size(844, 390),
    const Size(320, 568),
  ]) {
    for (final textScale in [1.0, 2.0]) {
      testWidgets(
        'holds together at ${size.width}x${size.height}, text x$textScale',
        (tester) => showLibrary(
          tester,
          size: size,
          textScale: textScale,
          notice: sampleNotice,
        ),
        variant: onAndroid,
      );
      testWidgets('editor holds together at ${size.width}x${size.height}, '
          'text x$textScale', (tester) async {
        await showLibrary(tester, size: size, textScale: textScale);
        if (find.text('edit').evaluate().isEmpty) {
          await tester.tap(find.text('The Essays'));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(find.text('edit'));
        await tester.tap(find.text('edit'));
        await tester.pumpAndSettle();
        expect(find.text('save'), findsOneWidget);
      }, variant: onAndroid);
    }
  }

  testWidgets('touch targets are large enough and labelled', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final size in [phone, tablet, const Size(1180, 820)]) {
      await showLibrary(tester, size: size);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }
    semantics.dispose();
  }, variant: onAndroid);
}
