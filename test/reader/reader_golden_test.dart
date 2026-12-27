import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/reading_position.dart';

import '../ui/library_harness.dart';
import 'reader_harness.dart';
import 'sample_pdf.dart';

/// Compared on Linux only, where CI draws them. After a deliberate change:
/// `flutter test --update-goldens test/reader/reader_golden_test.dart`
void main() {
  late Directory folder;
  late File book;
  setUpAll(() async {
    folder = Directory.systemTemp.createTempSync('scholion');
    book = File('${folder.path}/book.pdf')
      ..writeAsBytesSync((await SamplePdf.build()).bytes);
  });
  tearDownAll(() => folder.deleteSync(recursive: true));

  Future<void> matches(String name) => expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$name.png'),
  );

  /// Highlights and a note, on page 7 and the one after.
  Future<void> mark(ReaderRobot reader) async {
    final long = await reader.passage(7, 'Read not', 'consider.');
    final short = await reader.passage(7, 'some books are', 'parts;');
    final last = await reader.passage(8, 'Reading maketh', 'full man;');
    final marks = reader.annotations;
    final noted = marks.highlight([long], HighlightColor.ochre).single;
    marks
      ..setNote(noted.id, 'Close to the épojé: suspend the verdict, then look.')
      ..highlight([short], HighlightColor.rose)
      ..highlight([last], HighlightColor.slate);
    await reader.settle();
  }

  for (final brightness in Brightness.values) {
    final theme = brightness.name;

    testWidgets('marked, wide, $theme', (tester) async {
      final reader = ReaderRobot(tester, book);
      await reader.open(
        start: const ReadingPosition(pageIndex: 6, y: 0.4),
        brightness: brightness,
        pixelRatio: 2,
      );
      await mark(reader);
      await reader.select(7, const Offset(56, 380), const Offset(250, 400));
      await matches('reader_selection_$theme');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await reader.press('notes');
      await tester.tap(find.textContaining('“Read not'));
      await tester.pump(const Duration(milliseconds: 400));
      await reader.settle();
      await matches('reader_notes_$theme');
      await reader.close();
    }, variant: onWindows);

    testWidgets('a linked note beside its book, $theme', (tester) async {
      final reader = ReaderRobot(tester, book);
      await reader.open(
        start: const ReadingPosition(pageIndex: 6, y: 0.4),
        brightness: brightness,
        pixelRatio: 2,
      );
      await mark(reader);
      final notes = reader.notes;
      final other = notes.add(title: 'Attention is a choice')!;
      final note = notes.addFrom(
        reader.annotations.all.first,
        title: 'Reading without a verdict',
      )!;
      notes.edit(
        note.id,
        body:
            'Bacon asks the reader to weigh before agreeing or objecting.\n\n'
            'See [[${other.id}|Attention is a choice]].',
      );
      await reader.press('notes');
      await reader.press('Reading without a verdict');
      await matches('reader_note_$theme');
      await reader.press('edit');
      await reader.press('fill the window');
      await matches('reader_notepad_$theme');
      await reader.close();
    }, variant: onWindows);

    testWidgets('marked, phone, $theme', (tester) async {
      final reader = ReaderRobot(tester, book);
      await reader.open(
        start: const ReadingPosition(pageIndex: 6, y: 0.4),
        size: phone,
        brightness: brightness,
        pixelRatio: 2,
      );
      await mark(reader);
      await tester.longPressAt(reader.onPage(7, 100, 400));
      await tester.pump(const Duration(milliseconds: 400));
      await reader.settle();
      await matches('reader_phone_selection_$theme');
      await reader.pressPage(7, 100, 216);
      await matches('reader_phone_mark_$theme');
      await tester.tap(find.text('notes', skipOffstage: false).first);
      await tester.pumpAndSettle();
      await matches('reader_phone_notes_$theme');
      await reader.close();
    }, variant: onAndroid);

    testWidgets('wide, $theme', (tester) async {
      final reader = ReaderRobot(tester, book);
      await reader.open(
        start: const ReadingPosition(pageIndex: 6, y: 0.5),
        brightness: brightness,
        pixelRatio: 2,
      );
      await reader.press('contents');
      await reader.press('+');
      final mouse = await reader.grabScrollBar(40);
      await matches('reader_contents_$theme');
      await mouse.up();
      await reader.settle();
      await reader.press('contents');

      await reader.press('find');
      await tester.enterText(find.byType(TextField), 'studies');
      await tester.pump(const Duration(seconds: 1));
      await reader.untilShown('19 / 58');
      await matches('reader_find_$theme');
      await reader.press('close');

      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(seconds: 1));
      await matches('reader_undisturbed_$theme');
      await reader.close();
    }, variant: onWindows);

    testWidgets('phone, $theme', (tester) async {
      final reader = ReaderRobot(tester, book);
      await reader.open(
        start: const ReadingPosition(pageIndex: 6, y: 0.5),
        size: phone,
        brightness: brightness,
        pixelRatio: 2,
      );
      await matches('reader_phone_$theme');
      await tester.tap(find.text('contents'));
      await tester.pumpAndSettle();
      await matches('reader_phone_contents_$theme');
      await reader.close();
    }, variant: onAndroid);
  }
}
