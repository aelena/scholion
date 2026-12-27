import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/ui/library/book_details.dart';
import 'package:scholion/ui/library/book_list.dart';

import 'library_harness.dart';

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
    // search, all, reading
    for (var i = 0; i < 3; i++) {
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
        (tester) => showLibrary(tester, size: size, textScale: textScale),
        variant: onAndroid,
      );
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
