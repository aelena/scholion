import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/book_text.dart';
import 'package:scholion/data/reading_position.dart';
import 'package:scholion/design/tokens.dart';
import 'package:scholion/ui/notes/note_beside.dart';
import 'package:scholion/ui/reader/note_editor.dart';

import '../ui/library_harness.dart';
import 'ebook_robot.dart';

void main() {
  late EbookRobot reader;

  Map<String, Object?> lookOf(List<Object?> call) =>
      call.single! as Map<String, Object?>;

  testWidgets('it starts where the user left, and keeps the place', (
    tester,
  ) async {
    reader = EbookRobot(tester);
    await reader.open(
      start: const EpubPosition(
        cfi: 'epubcfi(/6/6!/4/8)',
        pageNumber: 6,
        pageCount: 20,
      ),
    );
    final asked = reader.page.callsOf('open').single.single! as Map;
    expect(asked['start'], 'epubcfi(/6/6!/4/8)');
    expect(find.text('5 / 20'), findsOneWidget);

    reader.move(page: 7, cfi: 'epubcfi(/6/6!/4/20)', offset: 0.33);
    await tester.pump();
    expect(find.text('7 / 20'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    final kept = reader.kept.last as EpubPosition;
    expect(
      (kept.cfi, kept.pageNumber, kept.pageCount),
      ('epubcfi(/6/6!/4/20)', 7, 20),
    );
    await reader.close();
  }, variant: onWindows);

  testWidgets('contents, links and the way back', (tester) async {
    reader = EbookRobot(tester);
    await reader.open();
    await reader.press('contents');
    expect(find.text('Of Studies'), findsWidgets);
    await reader.press('Of Gardens');
    expect(reader.page.callsOf('goTo').last, ['c3.xhtml', 13]);
    reader.move(page: 13, cfi: 'epubcfi(/6/8!/4/2)', offset: 0.6, entry: 3);
    await reader.rest();
    await reader.press('back to page 5');
    expect(reader.page.callsOf('goTo').last, ['epubcfi(/6/6!/4/2)', 5]);
    expect(find.textContaining('back to page'), findsNothing);

    // A link inside the book leaves a way back too.
    reader.page.say('leaving', {});
    await reader.rest();
    expect(find.text('back to page 13'), findsOneWidget);

    reader.page.say('address', {'href': 'https://example.org/essays'});
    expect(reader.opened, [Uri.parse('https://example.org/essays')]);
    await reader.close();
  }, variant: onWindows);

  testWidgets('the text can be changed, and stays so', (tester) async {
    reader = EbookRobot(tester);
    await reader.open();
    // A page has no other size, and nothing to write on.
    expect(find.text('whole page'), findsNothing);
    expect(find.text('pen'), findsNothing);

    double size() =>
        lookOf(reader.page.callsOf('setLook').last)['size']! as double;
    final normal = size();
    expect(normal, EbookMetrics.textSize);
    await reader.press('larger');
    expect(size(), closeTo(normal * 1.1, 0.001));

    await reader.press('text');
    await reader.press('garamond');
    await reader.press('by scrolling');
    await reader.press('narrow');
    await reader.press('open');
    final look = lookOf(reader.page.callsOf('setLook').last);
    expect(look['font'], 'garamond');
    expect(look['flow'], 'scrolling');
    expect(look['forcesLines'], isTrue);
    expect(look['lines'], EbookMetrics.lineHeight(LineSpacing.open));
    expect(
      reader.keptText.last,
      const BookText(
        size: 1.1,
        font: TextFont.garamond,
        flow: PageFlow.scrolling,
        width: LineWidth.narrow,
        spacing: LineSpacing.open,
      ),
    );

    // The words stay while they are used, and a press on the page closes them.
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('garamond'), findsOneWidget);
    reader.page.say('tapped', {});
    await reader.rest();
    expect(find.text('garamond'), findsNothing);
    await reader.close();
  }, variant: onWindows);

  testWidgets('a highlight, its note and its place', (tester) async {
    reader = EbookRobot(tester);
    await reader.open();
    await reader.select();
    await reader.press('note');
    final mark = reader.annotations.all.single;
    final anchor = mark.anchor! as EpubAnchor;
    expect(anchor.cfi, EbookRobot.phraseCfi);
    expect(
      (anchor.prefix, anchor.suffix),
      ('Of Expert Men', '; nor to believe'),
    );
    expect(mark.text, 'Read not to contradict and confute');
    final shown = reader.page.callsOf('showMarks').last.single! as List;
    expect((shown.single as Map)['cfi'], EbookRobot.phraseCfi);
    expect(find.byType(NoteEditor), findsOneWidget);
    // Typing goes into the note at once, and not to the page.
    expect(tester.testTextInput.hasAnyClients, isTrue);
    expect(reader.page.keyboardReleases, greaterThan(0));
    tester.testTextInput.enterText('Weigh and consider');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await reader.rest();

    // Its page is known once the page has found it.
    expect(find.textContaining('p. 9'), findsNothing);
    reader.page.say('placed', {'id': mark.id, 'page': 9});
    await reader.rest();
    expect(find.text('ochre, p. 9'), findsOneWidget);
    reader.page.say('placed', {'id': mark.id, 'page': null});
    await reader.rest();
    expect(find.text('ochre, unplaced'), findsOneWidget);
    await reader.close();
    expect(reader.annotations.all.single.note, 'Weigh and consider');
  }, variant: onWindows);

  testWidgets('a highlight has a notepad of its own', (tester) async {
    reader = EbookRobot(tester);
    await reader.open();
    await reader.select();
    final releases = reader.page.keyboardReleases;
    await reader.press('notepad');
    final mark = reader.annotations.all.single;
    expect(mark.anchor, isA<EpubAnchor>());
    // Typing goes into the note at once, and not to the page.
    expect(tester.testTextInput.hasAnyClients, isTrue);
    expect(reader.page.keyboardReleases, greaterThan(releases));
    tester.testTextInput.enterText('A **long** thought');
    await reader.press('fill the window');
    expect(tester.testTextInput.hasAnyClients, isTrue);
    expect(find.text('A **long** thought'), findsOneWidget);

    // The passage leads back to the words in the book.
    final passage = find.descendant(
      of: find.byType(NoteBeside),
      matching: find.textContaining('Read not to contradict'),
    );
    final jumps = reader.page.calls.length;
    await tester.tap(passage.last);
    await reader.rest();
    expect(find.text('fill the window'), findsOneWidget);
    expect(
      reader.page.calls.skip(jumps).expand((call) => call.$2).join(),
      contains(mark.id),
    );
    await reader.press('close note');
    expect(find.byType(NoteBeside), findsNothing);
    await reader.close();
  }, variant: onWindows);

  testWidgets('it opens at a highlight, however early that is asked', (
    tester,
  ) async {
    reader = EbookRobot(tester);
    await reader.open(waits: false, markedCfi: EbookRobot.phraseCfi);
    reader.page.say('ready', {});
    reader.move(page: 1, cfi: 'epubcfi(/6/2!/4/2)', offset: 0);
    await reader.rest();
    expect(reader.page.callsOf('goToMark'), isEmpty);
    reader.page.say('opened', {'isFixed': false});
    expect(reader.page.callsOf('goToMark'), [
      [reader.annotations.all.single.id, true],
    ]);
    await reader.close();
  }, variant: onWindows);

  testWidgets('it opens at words, however early that is asked', (tester) async {
    reader = EbookRobot(tester);
    await reader.open(waits: false, words: 'not to contradict');
    reader.page.say('ready', {});
    reader.move(page: 1, cfi: 'epubcfi(/6/2!/4/2)', offset: 0);
    await tester.pump(const Duration(seconds: 1));
    expect(reader.page.callsOf('find'), isEmpty);
    reader.page.say('opened', {'isFixed': false});
    await tester.pump(const Duration(seconds: 1));
    expect(reader.page.callsOf('find'), [
      ['not to contradict'],
    ]);
    reader.page.say('found', {'count': 1, 'current': 1, 'isRunning': false});
    await reader.rest();
    expect(find.text('not to contradict'), findsOneWidget);
    expect(find.text('1 / 1'), findsOneWidget);
    await reader.press('close');
    expect(find.byType(TextField), findsNothing);
    await reader.close();
  }, variant: onWindows);

  testWidgets('a pressed highlight can go', (tester) async {
    reader = EbookRobot(tester);
    await reader.open();
    await reader.select();
    await tester.tap(find.bySemanticsLabel(RegExp(r'(to|in) sage$')));
    await reader.rest();
    final mark = reader.annotations.all.single;
    expect(mark.colorName, 'sage');
    reader.page.say('pressed', {'id': mark.id, 'box': EbookRobot.box});
    await reader.rest();
    await reader.key('Delete');
    expect(reader.annotations.all, isEmpty);
    expect(reader.page.callsOf('showMarks').last.single, isEmpty);
    await reader.close();
  }, variant: onWindows);

  testWidgets('the selected words can be copied', (tester) async {
    reader = EbookRobot(tester);
    final copied = <String>[];
    EbookRobot.setClipboard(tester, copied.add);
    await reader.open();
    await reader.select();
    await reader.key('c', control: true);
    expect(copied, ['Read not to contradict and confute']);
    await reader.close();
  }, variant: onWindows);

  testWidgets('keys work wherever the keyboard is', (tester) async {
    reader = EbookRobot(tester);
    await reader.open();
    Object? turned() => reader.page.callsOf('turn').last.single;

    // In the app.
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    expect(turned(), 'next');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(turned(), 'left');
    // In the page.
    await reader.key('PageUp');
    expect(turned(), 'prev');
    await reader.key('End');
    expect(reader.page.callsOf('scrollTo').last, [1]);
    await reader.key('g', control: true);
    expect(find.byType(TextField), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await reader.rest();

    // The pen has no page to write on.
    await reader.key('p', control: true);
    expect(tester.takeException(), isNull);

    final before = reader.page.keyboardReleases;
    await reader.key('f', control: true);
    expect(find.byType(TextField), findsOneWidget);
    expect(reader.page.keyboardReleases, greaterThan(before));
    await reader.close();
  }, variant: onWindows);

  testWidgets('finding words', (tester) async {
    reader = EbookRobot(tester);
    await reader.open();
    await reader.press('find');
    await tester.enterText(find.byType(TextField), 'con');
    await tester.enterText(find.byType(TextField), 'confute');
    await tester.pump(const Duration(seconds: 1));
    expect(reader.page.callsOf('find').where((call) => call.single != ''), [
      ['confute'],
    ]);
    reader.page.say('found', {'count': 3, 'current': 2, 'isRunning': false});
    await reader.rest();
    expect(find.text('2 / 3'), findsOneWidget);
    await reader.press('next');
    expect(reader.page.callsOf('findNext'), hasLength(1));
    await reader.press('close');
    expect(reader.page.callsOf('find').last, ['']);
    await reader.close();
  }, variant: onWindows);

  testWidgets('a book that cannot be shown says so', (tester) async {
    reader = EbookRobot(tester);
    await reader.open(waits: false);
    reader.page
      ..say('ready', {})
      ..say('failed', {'reason': 'x'});
    await reader.rest();
    expect(find.textContaining('could not be opened'), findsOneWidget);
    await reader.close();
  }, variant: onWindows);

  testWidgets('a web view that is missing says so too', (tester) async {
    reader = EbookRobot(tester);
    await reader.open(waits: false);
    reader.page.fail();
    await reader.rest();
    expect(find.textContaining('could not be opened'), findsOneWidget);
    await reader.close();
  }, variant: onWindows);
}
