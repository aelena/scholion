import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../library_harness.dart';
import 'notes_harness.dart';

/// Compared on Linux only, where CI draws them. After a deliberate change:
/// `flutter test --update-goldens test/ui/notes/notes_golden_test.dart`
void main() {
  Future<void> matches(String name) => expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$name.png'),
  );

  for (final brightness in Brightness.values) {
    final theme = brightness.name;

    testWidgets('wide, $theme', (tester) async {
      final it = NotesRobot(tester);
      await it.fill();
      await it.show(brightness: brightness, pixelRatio: 2);
      await matches('notes_wide_$theme');
      await it.press('Reading without a verdict');
      await matches('note_wide_$theme');
      await it.press('edit');
      final text = tester.widget<TextField>(it.body).controller!.text;
      await tester.enterText(it.body, '$text Compare [[a');
      await tester.pumpAndSettle();
      await matches('note_writing_$theme');
    }, variant: onWindows);

    testWidgets('many notes, $theme', (tester) async {
      final it = NotesRobot(tester);
      await it.fill();
      it.crowd();
      await it.show(brightness: brightness, pixelRatio: 2);
      await matches('notes_many_$theme');
      await it.press('in sequence');
      await matches('notes_many_in_sequence_$theme');
    }, variant: onWindows);

    testWidgets('Markdown while it is written, $theme', (tester) async {
      final it = NotesRobot(tester);
      await it.fill();
      await it.show(brightness: brightness, pixelRatio: 2, openId: it.critic);
      await it.press('edit');
      await tester.enterText(
        it.body,
        '# On judgment\n'
        'To weigh is **not** to *waver*, and `both` may be ~~wrong~~ right.\n'
        '\n'
        '> Some books are to be tasted.\n'
        '\n'
        '- See [[Attention is a choice]]\n'
        '- and [the essay](https://example.org/studies)\n'
        '\n'
        '### The line with the *caret* shows its marks',
      );
      await tester.pumpAndSettle();
      await matches('note_markdown_$theme');
    }, variant: onWindows);

    testWidgets('by theme, by book and in sequence, $theme', (tester) async {
      final it = NotesRobot(tester);
      await it.fill();
      it.shelve();
      await it.show(brightness: brightness, pixelRatio: 2);
      await it.press('by theme');
      await matches('notes_by_theme_$theme');
      await it.press('by book');
      await matches('notes_by_book_$theme');
      await it.press('in sequence');
      await matches('notes_in_sequence_$theme');
    }, variant: onWindows);

    testWidgets('phone, $theme', (tester) async {
      final it = NotesRobot(tester);
      await it.fill();
      await it.show(size: phone, brightness: brightness, pixelRatio: 2);
      await matches('notes_phone_$theme');
      await it.press('by book');
      await matches('notes_by_book_phone_$theme');
      await it.press('latest');
      await it.press('Reading without a verdict');
      await matches('note_phone_$theme');
    }, variant: onAndroid);
  }
}
