import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/reading_position.dart';

import '../ui/library_harness.dart' show onAndroid, onWindows, phone;

import 'package:scholion/ui/notes/note_beside.dart';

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
    // It opens beside the page, and waits for words.
    final id = it.notes.all.single.id;
    expect(find.byType(NoteBeside), findsOneWidget);
    // Letters that would colour or delete a highlight are only letters here.
    await it.pressPage(7, 80, 156);
    await tester.tap(find.byType(TextField).last);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('close'), findsNothing);
    expect(it.annotations.all, hasLength(1));
    await tester.enterText(find.byType(TextField).last, 'Weigh');
    await it.press('close note');
    expect(find.byType(NoteBeside), findsNothing);
    expect(it.notes.byId(id)!.body, 'Weigh');
    expect(it.notes.cited(id).single.annotationId, mark.id);
    expect(it.notes.entry(id)!.title, isNotEmpty);
    await it.close();
  }, variant: onWindows);

  testWidgets('what is typed after `note` goes into the note', (tester) async {
    final it = ReaderRobot(tester, book);
    await it.open(start: start);
    await select(it);
    await it.press('note');
    // As a keyboard does it: into what has the cursor, without a press first.
    expect(tester.testTextInput.hasAnyClients, isTrue);
    tester.testTextInput.enterText('Weigh, see https://example.org/a now');
    await it.press('done');
    final mark = it.annotations.all.single;
    expect(mark.note, 'Weigh, see https://example.org/a now');

    // The address opens, and the linked note shows the same words.
    await tester.tapOnText(find.textRange.ofSubstring('https://example.org/a'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(it.opened, [Uri.parse('https://example.org/a')]);
    it.notes.addFrom(mark, title: 'On studies');
    await tester.pump();
    await it.press('On studies');
    expect(tester.testTextInput.hasAnyClients, isTrue);
    expect(
      find.descendant(
        of: find.byType(NoteBeside),
        matching: find.textContaining('Weigh, see'),
      ),
      findsOneWidget,
    );

    // Going on with the note starts at its end.
    await it.press('close note');
    await it.press('notes');
    if (find.text('edit').evaluate().isEmpty) await it.press('“${mark.text}”');
    await it.press('edit');
    final field = tester.widget<EditableText>(find.byType(EditableText).last);
    expect(field.focusNode.hasFocus, isTrue);
    expect(field.controller.selection.baseOffset, mark.note!.length);
    await it.close();
  }, variant: onWindows);

  testWidgets('a highlight has a notepad of its own', (tester) async {
    final it = ReaderRobot(tester, book);
    await it.open(start: start);
    await select(it);
    await it.press('notepad');
    final id = it.notes.all.single.id;
    expect(tester.testTextInput.hasAnyClients, isTrue);
    tester.testTextInput.enterText('A **long** thought');
    // It moves over the page and back while it is being written.
    await it.press('fill the window');
    expect(tester.testTextInput.hasAnyClients, isTrue);
    expect(find.text('A **long** thought'), findsOneWidget);
    expect(tester.getSize(find.byType(NoteBeside)).width, greaterThan(1000));
    await it.press('beside the book');
    expect(tester.getSize(find.byType(NoteBeside)).width, lessThan(700));
    await it.press('close note');
    expect(it.notes.byId(id)!.body, 'A **long** thought');

    // The same one opens again, ready to go on at its end.
    await it.pressPage(7, 80, 156);
    await it.press('notepad');
    expect(it.notes.all, hasLength(1));
    final field = tester.widget<EditableText>(find.byType(EditableText).last);
    expect(field.focusNode.hasFocus, isTrue);
    expect(field.controller.text, 'A **long** thought');
    expect(field.controller.selection.baseOffset, 18);
    await it.close();
  }, variant: onWindows);

  testWidgets('a selection starts a theme without leaving the page', (
    tester,
  ) async {
    final it = ReaderRobot(tester, book);
    await it.open(start: start);
    it.notes.add(title: 'On studies');
    await select(it);
    await it.press('link');
    await tester.enterText(find.byType(TextField), 'judgment');
    await tester.pump();
    await it.press('new theme “judgment”');
    await it.settle();
    expect(find.byType(NoteBeside), findsNothing);
    expect(find.textContaining('judgment'), findsWidgets);
    final theme = it.notes.ideas().themes.single;
    expect(theme.title, 'judgment');
    expect(theme.quotes, [it.annotations.all.single.id]);
    await tester.pump(const Duration(seconds: 11));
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
    expect(find.byType(NoteBeside), findsOneWidget);

    // Its passage leads back to the page from anywhere in the book.
    unawaited(it.controller.goToPage(pageNumber: 18));
    await tester.pump(const Duration(milliseconds: 400));
    await it.settle();
    await tester.tap(find.text('Bacon, 7'));
    await it.settle();
    await it.wake();
    expect(find.text('7 / 21'), findsOneWidget);

    // In a narrow window the note opens by itself.
    await it.close();
    await it.open(start: start, size: const Size(900, 900));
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

  testWidgets('a note deleted beside its book can come back', (tester) async {
    final it = ReaderRobot(tester, book);
    await it.open(start: start);
    final other = it.notes.add(title: 'Other')!;
    final note = it.notes.add(
      title: 'On studies',
      body: 'See [[${other.id}|Other]]',
    )!;
    await it.close();
    await it.open(start: start, noteId: note.id);
    await tester.tap(find.text('Other').last);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('linked from'), findsOneWidget);
    await it.press('back');
    await it.press('delete note');
    expect(find.text('Note deleted.'), findsOneWidget);
    await it.press('undo');
    expect(find.text('linked notes'), findsOneWidget);
    await it.press('delete note');
    await tester.pump(const Duration(seconds: 11));
    await tester.pump();
    expect(find.byType(NoteBeside), findsNothing);
    await it.close();
  }, variant: onWindows);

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
