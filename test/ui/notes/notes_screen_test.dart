import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/zettel.dart';

import '../library_harness.dart';
import 'notes_harness.dart';

void main() {
  /// Presses the words of a link in a note's text.
  Future<void> pressLink(WidgetTester tester, String words) async {
    await tester.tapOnText(find.textRange.ofSubstring(words).first);
    await tester.pumpAndSettle();
  }

  testWidgets('a new note exists once something is written', (tester) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show();
    expect(find.text('four notes'), findsOneWidget);
    await it.press('new note');
    await it.press('notes');
    expect(find.text('four notes'), findsOneWidget);

    await it.press('new note');
    await tester.enterText(it.title, 'On  silence');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    // The keys are with the text now.
    tester.testTextInput.enterText('It is not nothing.');
    await tester.pump();
    // Left at once, without a pause.
    await it.press('notes');
    expect(find.text('five notes'), findsOneWidget);
    expect(find.text('On silence'), findsOneWidget);
    expect(find.text('It is not nothing.'), findsOneWidget);
  }, variant: onWindows);

  testWidgets('going to the title and back loses nothing', (tester) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show(openId: it.critic);
    await it.press('edit');
    await tester.enterText(it.body, 'Just typed');
    await tester.enterText(it.title, 'Taste');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(find.text('Just typed'), findsOneWidget);
    await it.press('done');
    expect(find.text('Just typed', findRichText: true), findsOneWidget);
    expect(it.notes.byId(it.critic)!.body, 'Just typed');
    expect(it.notes.byId(it.critic)!.title, 'Taste');
  }, variant: onWindows);

  testWidgets('notes are found by theme, book and sequence', (tester) async {
    final it = NotesRobot(tester);
    await it.fill();
    it.shelve();
    await it.show();
    await it.press('by theme');
    // An index gives two places to start, and the rest when asked.
    expect(find.text('Judgment'), findsOneWidget);
    expect(find.textContaining('A critic must'), findsOneWidget);
    expect(find.text('three notes'), findsOneWidget);
    expect(find.textContaining(' more'), findsNothing);
    await it.press('by book');
    expect(find.text('The Essays'), findsOneWidget);
    expect(find.text('p. 204'), findsOneWidget);
    // The name of a book finds its notes, whatever they say.
    await tester.enterText(find.byType(TextField), 'essays');
    await tester.pumpAndSettle();
    expect(find.text('The Essays'), findsOneWidget);
    expect(find.text('no book'), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await it.press('in sequence');
    expect(find.text('1b1'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'silence');
    await tester.pumpAndSettle();
    expect(find.text('1b1'), findsOneWidget);
    expect(find.text('1b'), findsNothing);
    await tester.enterText(find.byType(TextField), 'nowhere');
    await tester.pumpAndSettle();
    expect(find.text('No note matches.'), findsOneWidget);
  }, variant: onWindows);

  testWidgets('a book is opened from the notes on it', (tester) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show();
    await it.press('by book');
    await it.press('open book');
    await it.press('The Essays');
    expect(it.openedBooks, hasLength(2));
    // The page beside a note leads to the passage itself.
    await it.press('p. 204');
    expect(it.openedPassages.single.page, 204);

    await tester.tap(find.textContaining('Reading without a verdict').first);
    await tester.pumpAndSettle();
    await it.press('open in book');
    expect(it.openedPassages, hasLength(2));
  }, variant: onWindows);

  testWidgets('long lists show a part at a time', (tester) async {
    final it = NotesRobot(tester);
    await it.fill();
    it.crowd();
    await it.show();
    expect(find.text('1 to 50 of 65 notes'), findsOneWidget);
    await it.press('next');
    expect(find.text('51 to 65 of 65 notes'), findsOneWidget);
    expect(find.text('next'), findsNothing);
    // A search starts at its first page.
    await tester.enterText(find.byType(TextField), 'exercise');
    await tester.pumpAndSettle();
    expect(find.text('1 to 50 of 60 notes'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');

    await it.press('by theme');
    expect(find.text('60 notes'), findsOneWidget);
    expect(find.text('64 notes, one theme'), findsOneWidget);
    expect(find.textContaining('Exercise'), findsNWidgets(2));
    await it.press('50 more');
    expect(find.textContaining('Exercise'), findsAtLeast(10));

    await it.press('in sequence');
    expect(find.text('60 notes'), findsOneWidget);
    expect(find.textContaining('Exercise'), findsNWidgets(5));
  }, variant: onWindows);

  testWidgets('a note is continued, and read in order', (tester) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show(openId: it.critic);
    await it.press('continue');
    await tester.enterText(find.byType(TextField).last, 'Taste');
    await tester.pumpAndSettle();
    await it.press('new note “Taste”');
    // The new note is open and waits for words.
    final next = it.notes.shelves.around(it.critic).next!;
    expect(next.title, 'Taste');
    expect(tester.testTextInput.hasAnyClients, isTrue);
    tester.testTextInput.enterText('It can be learnt.');
    await it.press('A critic must take sides');
    expect(it.notes.byId(next.id)!.body, 'It can be learnt.');
    expect(it.notes.shelves.around(next.id).previous!.id, it.critic);

    // A note that is there already can come next too.
    await it.press('continue');
    await tester.enterText(find.byType(TextField).last, 'attention');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(it.notes.shelves.sequences.map((row) => row.number), [
      '1',
      '1a',
      '1a1',
      '1b',
    ]);
  }, variant: onWindows);

  testWidgets('a note is linked without knowing [[', (tester) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show(openId: it.critic);
    await it.press('link a note');
    await it.press('Attention is a choice');
    expect(it.notes.linkedFrom(it.critic), hasLength(2));
    expect(
      it.notes.byId(it.critic)!.body,
      endsWith(' [[${it.attention}|Attention is a choice]]'),
    );

    // Selected words say what to look for.
    await tester.enterText(it.body, 'On attention');
    tester.widget<TextField>(it.body).controller!.selection =
        const TextSelection(baseOffset: 3, extentOffset: 12);
    await it.press('link a note');
    await it.press('Attention is a choice');
    expect(find.text('On [[Attention is a choice]]'), findsOneWidget);
    // Writing goes on behind it.
    expect(tester.widget<TextField>(it.body).focusNode!.hasFocus, isTrue);
  }, variant: onWindows);

  testWidgets('typing [[ offers notes, and Enter links one', (tester) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show(openId: it.critic);
    await it.press('edit');
    await tester.enterText(it.body, 'As in [[att');
    await tester.pumpAndSettle();
    expect(find.text('Attention is a choice'), findsOneWidget);
    expect(find.text('new note “att”'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('As in [[Attention is a choice]]'), findsOneWidget);
    expect(find.text('new note “att”'), findsNothing);
    // Already among the linked notes, and stored with its id.
    expect(it.notes.linkedFrom(it.critic).single.id, it.attention);
    expect(
      it.notes.byId(it.critic)!.body,
      'As in [[${it.attention}|Attention is a choice]]',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await pressLink(tester, 'Attention is a choice');
    expect(find.text('linked from'), findsOneWidget);
    expect(find.text('A critic must take sides'), findsOneWidget);
  }, variant: onWindows);

  testWidgets('a link can make its note', (tester) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show(openId: it.critic);
    await it.press('edit');
    await tester.enterText(it.body, '[[Taste');
    await tester.pumpAndSettle();
    await it.press('new note “Taste”');
    expect(it.notes.linkedFrom(it.critic).single.title, 'Taste');

    // Or later, when a link that was only typed is pressed.
    await tester.enterText(it.body, 'See [[Judgment]].');
    await it.press('done');
    expect(it.notes.linkedFrom(it.critic), isEmpty);
    await pressLink(tester, 'Judgment');
    expect(it.notes.linkedFrom(it.critic).single.title, 'Judgment');
    expect(tester.widget<TextField>(it.title).controller!.text, 'Judgment');
    await it.press('back');
    expect(find.text('write your own thoughts here'), findsNothing);
  }, variant: onWindows);

  testWidgets('Escape closes the list and keeps writing', (tester) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show(openId: it.critic);
    await it.press('edit');
    await tester.enterText(it.body, '[[a');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('new note “a”'), findsNothing);
    expect(find.text('[[a'), findsOneWidget);
    await tester.enterText(it.body, '[[at');
    await tester.pumpAndSettle();
    expect(find.text('new note “at”'), findsNothing);
  }, variant: onWindows);

  testWidgets('a renamed note is renamed wherever it is linked', (
    tester,
  ) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show(openId: it.attention);
    await tester.enterText(it.title, 'Attention is a gift');
    await it.pause();
    await it.press('Reading without a verdict');
    expect(find.textRange.ofSubstring('Attention is a gift'), findsWidgets);
    expect(find.textRange.ofSubstring('Attention is a choice'), findsNothing);
  }, variant: onWindows);

  testWidgets('how two notes are linked can be changed', (tester) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show(openId: it.verdict);
    await it.press('extends');
    await it.press('is an example of');
    expect(find.text('example of'), findsOneWidget);
    expect(
      it.notes.linkedFrom(it.verdict).single.relation,
      LinkRelation.exampleOf,
    );
  }, variant: onWindows);

  testWidgets('a note can be tagged, and found by its tags', (tester) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show(openId: it.critic);
    await it.press('tags');
    await tester.enterText(find.byType(TextField).last, 'theme, taste,, theme');
    await it.press('save');
    expect(find.text('theme, taste'), findsOneWidget);
    expect(it.notes.byId(it.critic)!.tags, ['theme', 'taste']);
    expect(it.notes.search('taste').single.id, it.critic);
  }, variant: onWindows);

  testWidgets('a cited passage opens its book', (tester) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show(openId: it.verdict);
    await it.press('Bacon, 204');
    expect(it.openedPassages.single.bookId, 'bk_1');
  }, variant: onWindows);

  testWidgets('searching finds title, text and cited words', (tester) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show();
    await tester.enterText(it.title, 'confute');
    await tester.pumpAndSettle();
    expect(find.text('one note'), findsOneWidget);
    expect(find.text('Reading without a verdict'), findsOneWidget);
    await tester.enterText(it.title, 'nowhere');
    await tester.pumpAndSettle();
    await it.press('show all');
    expect(find.text('four notes'), findsOneWidget);
  }, variant: onWindows);

  testWidgets('a note is deleted from the list, and comes back', (
    tester,
  ) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show();
    final first = it.notes.all.first;
    await it.press('delete');
    expect(it.notes.entry(first.id), isNull);
    expect(it.notes.all, hasLength(3));
    await it.press('undo');
    expect(it.notes.entry(first.id), isNotNull);
    // The passage it cites was never touched.
    expect(it.notes.cited(it.verdict), hasLength(1));
  }, variant: onWindows);

  testWidgets('a deleted note can come back for a while', (tester) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show();
    await it.press('Attention is a choice');
    await it.press('delete note');
    expect(find.text('three notes'), findsOneWidget);
    await it.press('undo');
    expect(find.text('linked from'), findsOneWidget);
    await it.press('delete note');
    await tester.pump(const Duration(seconds: 11));
    expect(find.text('undo'), findsNothing);
    // The link to it reads as plain words.
    await it.press('Reading without a verdict');
    expect(find.text('linked notes'), findsNothing);
    expect(find.textRange.ofSubstring('Attention is a choice'), findsOneWidget);
  }, variant: onWindows);

  testWidgets('pressing the text writes on from there', (tester) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show(openId: it.critic);
    final start = tester.getTopLeft(
      find.textContaining('To weigh', findRichText: true),
    );
    await tester.tapAt(start + const Offset(1, 10));
    await tester.pumpAndSettle();
    final text = tester.widget<TextField>(it.body).controller!;
    expect(text.selection.baseOffset, 0);
    // Pressing beside it ends the writing.
    await tester.tapAt(const Offset(1300, 500), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
  }, variant: onWindows);

  testWidgets('back goes through the notes, then to the list', (tester) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show();
    await it.press('A critic must take sides');
    await it.press('Reading without a verdict');
    await it.press('back');
    expect(
      tester.widget<TextField>(it.title).controller!.text,
      'A critic must take sides',
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('four notes'), findsOneWidget);
  }, variant: onAndroid);

  testWidgets('markup is drawn, and nothing in it runs or loads', (
    tester,
  ) async {
    final it = NotesRobot(tester);
    await it.fill();
    final id = it.repository
        .add(
          title: 'Markup',
          body:
              '# Head\n\n- one\n- **two**\n\n> said\n\n1. first\n\n'
              '```\nlet x\n```\n\n<script>x</script>\n\n'
              '![a map](https://example.com/a.png) '
              '[site](https://example.com) line\nbreak',
        )
        .id;
    it.notes.refresh();
    await it.show(openId: id);
    expect(find.byType(Image), findsNothing);
    expect(find.textRange.ofSubstring('<script>x</script>'), findsOneWidget);
    expect(find.textRange.ofSubstring('a map'), findsOneWidget);
    expect(find.textRange.ofSubstring('**'), findsNothing);
    await pressLink(tester, 'site');
    expect(it.openedAddresses.single.host, 'example.com');
  }, variant: onWindows);

  for (final size in [phone, tablet, desktop]) {
    testWidgets('fits ${size.width.round()} wide at twice the text size', (
      tester,
    ) async {
      final it = NotesRobot(tester);
      await it.fill();
      await it.show(size: size, textScale: 2);
      expect(tester.takeException(), isNull);
      await it.press('Reading without a verdict');
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('edit'));
      await it.press('edit');
      expect(tester.takeException(), isNull);
    }, variant: onAndroid);
  }
}
