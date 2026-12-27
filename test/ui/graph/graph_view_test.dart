import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/zettel.dart';
import 'package:scholion/ui/graph/graph_map.dart';

import '../../graph_sample.dart';
import '../library_harness.dart';
import 'graph_harness.dart';

void main() {
  Finder semantics(String label) => find.bySemanticsLabel(label);

  testWidgets('a shared quote leads from one theme to the other', (
    tester,
  ) async {
    final it = GraphRobot(tester);
    await it.fill();
    await it.show();
    expect(find.text('four themes, 19 quotes, nine books'), findsOneWidget);
    await it.press('manifesting');
    expect(find.text('8 quotes · 5 books'), findsOneWidget);
    await tester.tap(find.textContaining('Affirmation pure').first);
    await tester.pumpAndSettle();
    expect(find.text('themes'), findsOneWidget);
    await it.press('dark psychology', last: true);
    expect(find.text('7 quotes · 3 books'), findsOneWidget);
    await it.press('all themes');
    expect(find.text('four themes, 19 quotes, nine books'), findsOneWidget);
  }, variant: onWindows);

  testWidgets('a link changed in the graph changes in the note', (
    tester,
  ) async {
    final it = GraphRobot(tester);
    await it.fill();
    await it.show();
    expect(
      semantics('Attention is a choice contradicts habit'),
      findsOneWidget,
    );
    await it.press('contradicts');
    await it.press('supports');
    expect(
      it.repository.linkedFrom(choice).map((it) => (it.id, it.relation)),
      contains((habit, LinkRelation.supports)),
    );
    expect(semantics('Attention is a choice supports habit'), findsOneWidget);

    // The note shows it, and leads back.
    await it.press('Attention is a choice');
    await it.press('open note');
    expect(find.text('supports'), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.byType(GraphMap), findsOneWidget);
  }, variant: onWindows);

  testWidgets('a removed link and a removed quote can be undone', (
    tester,
  ) async {
    final it = GraphRobot(tester);
    await it.fill();
    await it.show();
    await it.press('contradicts');
    await it.press('remove link');
    expect(it.repository.ideas().link(choice, habit), isNull);
    expect(find.text('Link removed.'), findsOneWidget);
    await it.press('undo');
    expect(it.repository.ideas().link(choice, habit), isNotNull);

    await tester.tap(find.textContaining('Affirmation pure').first);
    await tester.pumpAndSettle();
    await it.press('remove');
    expect(it.repository.ideas().themesOf(quoteId(6)), hasLength(1));
    await it.press('undo');
    expect(it.repository.ideas().themesOf(quoteId(6)), hasLength(2));
    // The word goes by itself.
    await it.press('remove');
    await tester.pump(const Duration(seconds: 11));
    expect(find.text('undo'), findsNothing);
  }, variant: onWindows);

  testWidgets('a quote gets a new theme', (tester) async {
    final it = GraphRobot(tester);
    await it.fill();
    await it.show();
    await tester.tap(find.textContaining('Affirmation pure').first);
    await tester.pumpAndSettle();
    await it.press('add a theme');
    // Only the themes that it does not have.
    expect(find.text('Attention is a choice'), findsNothing);
    await tester.enterText(find.byType(TextField), 'crowds');
    await tester.pumpAndSettle();
    await it.press('new theme “crowds”');
    expect(it.repository.ideas().themesOf(quoteId(6)).map((it) => it.title), [
      'crowds',
      'dark psychology',
      'manifesting',
    ]);
    expect(find.text('crowds'), findsWidgets);
  }, variant: onWindows);

  testWidgets('a note is linked without writing [[', (tester) async {
    final it = GraphRobot(tester);
    await it.fill();
    await it.show();
    await it.press('manifesting');
    await it.press('link a note');
    await it.press('attention', last: true);
    // Its words come next.
    await it.press('contradicts', last: true);
    expect(
      it.repository.ideas().link(manifesting, attention)!.relation,
      LinkRelation.contradicts,
    );
  }, variant: onWindows);

  testWidgets('a suggestion is kept or dismissed', (tester) async {
    final it = GraphRobot(tester);
    await it.fill();
    await it.show();
    await it.press('manifesting');
    final [first, second, ...] = it.notes.suggestFor(manifesting);
    await it.press('dismiss');
    expect(
      it.notes.suggestFor(manifesting).map((it) => it.passage.annotationId),
      isNot(contains(first.passage.annotationId)),
    );
    await it.press('keep');
    expect(
      it.repository.byId(manifesting)!.sources.map((it) => it.annotationId),
      contains(second.passage.annotationId),
    );
  }, variant: onWindows);

  testWidgets('a quote opens in its book', (tester) async {
    final it = GraphRobot(tester);
    await it.fill();
    await it.show();
    await tester.tap(find.textContaining('Affirmation pure').first);
    await tester.pumpAndSettle();
    await it.press('open in book');
    expect(it.opened.single.$1, quoteId(6));
  }, variant: onWindows);

  testWidgets('the list does it all with the keys alone', (tester) async {
    final it = GraphRobot(tester);
    await it.fill();
    await it.show();
    await it.press('list');

    Future<void> key(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    String focused() {
      final texts = find.descendant(
        of: find.byElementPredicate(
          (element) => element == FocusManager.instance.primaryFocus?.context,
        ),
        matching: find.byType(Text),
      );
      return [
        for (final text in tester.widgetList<Text>(texts))
          text.data ?? text.textSpan!.toPlainText(),
      ].join(' ');
    }

    Future<void> tabTo(String words) async {
      for (var i = 0; i < 80; i++) {
        if (focused().startsWith(words)) return;
        await key(LogicalKeyboardKey.tab);
      }
      fail('The keys never reach “$words”.');
    }

    // A named link.
    await tabTo('Attention is a choice contradicts this');
    await key(LogicalKeyboardKey.enter);
    expect(focused(), 'Attention is a choice');
    await tabTo('supports');
    await key(LogicalKeyboardKey.enter);
    expect(
      it.repository.ideas().link(choice, habit)!.relation,
      LinkRelation.supports,
    );
    // Back to where it was in the list, and on to a quote below.
    await key(LogicalKeyboardKey.escape);
    expect(focused(), startsWith('Attention is a choice'));
    await tabTo('The repeated statement');
    await key(LogicalKeyboardKey.enter);
    expect(focused(), 'open in book');
    await tabTo('remove');
    await key(LogicalKeyboardKey.enter);
    expect(it.repository.ideas().themesOf(quoteId(11)), hasLength(1));
  }, variant: onWindows);

  testWidgets('without themes it says what one is', (tester) async {
    final it = GraphRobot(tester);
    await it.fill(isEmpty: true);
    it.notes.add(title: 'A note');
    await it.show();
    await it.press('new theme');
    await tester.enterText(find.byType(TextField), 'silence');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('0 quotes · 0 books'), findsOneWidget);
    expect(it.repository.ideas().themes.single.title, 'silence');
  }, variant: onWindows);

  testWidgets('a theme that is deleted is left', (tester) async {
    final it = GraphRobot(tester);
    await it.fill();
    await it.show();
    await it.press('habit');
    await it.press('open note');
    await it.press('delete note');
    expect(find.textContaining('three themes, 17 quotes'), findsOneWidget);
    expect(find.text('Note deleted.'), findsOneWidget);
  }, variant: onWindows);

  testWidgets('back leaves the theme, then the graph', (tester) async {
    final it = GraphRobot(tester);
    await it.fill();
    await it.show(size: phone);
    await it.press('habit');
    expect(find.text('all themes'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('all themes'), findsNothing);
    expect(find.byType(GraphMap), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(GraphMap), findsNothing);
    expect(find.text('six notes'), findsOneWidget);
  }, variant: onAndroid);

  testWidgets('a dot is pressed on a phone', (tester) async {
    final it = GraphRobot(tester);
    await it.fill();
    await it.show(size: phone);
    final map = tester.widget<GraphMap>(find.byType(GraphMap));
    final spot = map.drawing.spots.firstWhere((it) => it.id == quoteId(7));
    final canvas = tester.renderObject<RenderBox>(
      find
          .descendant(of: find.byType(GraphMap), matching: find.byType(Stack))
          .first,
    );
    await tester.tapAt(
      canvas.localToGlobal(spot.rect.center + const Offset(9, 9)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('He who seeks to deceive'), findsOneWidget);
    expect(find.text('open in book'), findsOneWidget);
  }, variant: onAndroid);

  for (final (name, size) in [
    ('phone', phone),
    ('phone on its side', const Size(844, 390)),
    ('tablet', tablet),
    ('desktop', desktop),
  ]) {
    testWidgets('large text fits on a $name', (tester) async {
      final it = GraphRobot(tester);
      await it.fill();
      await it.show(size: size, textScale: 2);
      await it.press('list');
      await it.press('graph');
      expect(tester.takeException(), isNull);
      expect(find.byType(GraphMap), findsOneWidget);
    }, variant: onAndroid);
  }
}
