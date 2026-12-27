import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/reading_position.dart';

import '../ui/library_harness.dart' show onAndroid, onWindows, phone;
import 'reader_harness.dart';
import 'sample_pdf.dart';

void main() {
  late Directory folder;
  late File book;
  setUpAll(() async {
    folder = Directory.systemTemp.createTempSync('scholion');
    book = File('${folder.path}/book.pdf')
      ..writeAsBytesSync((await SamplePdf.build()).bytes);
  });
  tearDownAll(() => folder.deleteSync(recursive: true));

  const start = ReadingPosition(pageIndex: 6, y: 0.4);
  Future<void> select(ReaderRobot it) =>
      it.select(7, const Offset(56, 156), const Offset(200, 176));
  Future<Annotation> highlight(ReaderRobot it) async =>
      it.annotations.highlight([
        await it.passage(7, 'Read not', 'consider.'),
      ], HighlightColor.ochre).single;

  testWidgets('a selection becomes a note of its own', (tester) async {
    final it = ReaderRobot(tester, book);
    await it.open(start: start);
    await select(it);
    await it.press('link');
    await it.press('new note');
    final mark = it.annotations.all.single;
    final id = it.openedNotes.single;
    expect(it.notes.cited(id).single.annotationId, mark.id);
    expect(it.notes.entry(id)!.title, isNotEmpty);
    await it.close();
  }, variant: onWindows);

  testWidgets('a highlight joins a note, which the list then names', (
    tester,
  ) async {
    final it = ReaderRobot(tester, book);
    await it.open(start: start);
    final note = it.notes.add(title: 'On studies')!;
    await select(it);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byType(TextField), 'stud');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(milliseconds: 400));
    await it.settle();
    expect(find.text('Linked to “On studies”.'), findsOneWidget);
    expect(it.notes.cited(note.id), hasLength(1));
    await it.press('notes');
    await it.press('On studies');
    expect(it.openedNotes, [note.id]);
    await it.close();
  }, variant: onWindows);

  testWidgets('deleting a highlight offers to delete the note it left', (
    tester,
  ) async {
    final it = ReaderRobot(tester, book);
    await it.open(start: start);
    final mark = await highlight(it);
    final note = it.notes.addFrom(mark)!;
    await it.press('notes');
    await it.press('“${mark.text}”');
    await it.press('delete');
    expect(it.notes.cited(note.id), isEmpty);
    await it.press('delete its note too');
    expect(it.notes.entry(note.id), isNull);
    await it.press('undo');
    expect(it.notes.cited(note.id).single.annotationId, mark.id);
    await it.close();
  }, variant: onWindows);

  testWidgets('a phone shows the notes in the sheet of a highlight', (
    tester,
  ) async {
    final it = ReaderRobot(tester, book);
    await it.open(start: start, size: phone);
    final mark = await highlight(it);
    it.notes.addFrom(mark, title: 'On studies');
    await it.press('notes');
    await tester.tap(find.text('“${mark.text}”'));
    await tester.pump(const Duration(milliseconds: 400));
    await it.settle();
    // The list has faded away.
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('link'), findsOneWidget);
    await tester.tap(find.text('On studies'));
    expect(it.openedNotes, hasLength(1));
    await it.close();
  }, variant: onAndroid);

  testWidgets('a book can open at a highlight', (tester) async {
    final it = ReaderRobot(tester, book);
    await it.open(start: start);
    final mark = await highlight(it);
    await it.close();
    await it.open(
      start: const ReadingPosition(pageIndex: 18, y: 0.5),
      annotationId: mark.id,
    );
    await it.settle();
    await it.wake();
    expect(find.text('7 / 21'), findsOneWidget);
    // It is pressed, so its words are there.
    expect(find.text('delete'), findsOneWidget);
    await it.close();
  }, variant: onWindows);
}
