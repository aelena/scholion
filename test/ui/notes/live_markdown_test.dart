import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/design/theme.dart';
import 'package:scholion/design/tokens.dart';
import 'package:scholion/ui/notes/live_markdown.dart';

import '../library_harness.dart';
import 'notes_harness.dart';

void main() {
  /// What is seen of [text] with the caret at [caret].
  Future<String> seen(
    WidgetTester tester,
    String text,
    int caret, {
    TextRange composing = TextRange.empty,
  }) async {
    final controller = LiveMarkdownController(text)
      ..value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: caret),
        composing: composing,
      );
    addTearDown(controller.dispose);
    late TextSpan span;
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        home: Builder(
          builder: (context) {
            span = controller.buildTextSpan(
              context: context,
              style: AppType.noteBody,
              withComposing: true,
            );
            return const SizedBox();
          },
        ),
      ),
    );
    // Every letter has to be there, or the caret would be in the wrong place.
    expect(span.toPlainText(), text);
    final shown = StringBuffer();
    for (final part in span.children!.cast<TextSpan>()) {
      if (part.style?.fontSize != AppType.hiddenMark.fontSize) {
        shown.write(part.text);
      }
    }
    return '$shown';
  }

  testWidgets('marks are seen only in the line with the caret', (tester) async {
    for (final (text, shown) in [
      ('# Title', 'Title'),
      ('a **b** *c* __d__ _e_ ~~f~~', 'a b c d e f'),
      ('***both***', 'both'),
      ('**a *b* c**', 'a b c'),
      ('`a **b**`', 'a **b**'),
      ('snake_case_name 2 * 3 * 4', 'snake_case_name 2 * 3 * 4'),
      ('[[Title]] [[Title|words]]', 'Title words'),
      ('[words](https://a.example/b_c_d)', 'words'),
      ('https://a.example/b_c_d*e*', 'https://a.example/b_c_d*e*'),
      ('```\n# not a *heading*\n```', '```\n# not a *heading*\n```'),
      ('- a\n1. b\n> c', '- a\n1. b\n> c'),
    ]) {
      expect(await seen(tester, '$text\n', text.length + 1), '$shown\n');
      final first = text.split('\n').first;
      expect(await seen(tester, text, 0), startsWith(first));
    }
  });

  testWidgets('letters that are still being composed stay in place', (
    tester,
  ) async {
    expect(
      await seen(
        tester,
        '# A\nto **weigh** e',
        17,
        composing: const TextRange(start: 16, end: 17),
      ),
      'A\nto **weigh** e',
    );
  });

  testWidgets('words and keys format the text, and Enter goes on', (
    tester,
  ) async {
    final it = NotesRobot(tester);
    await it.fill();
    await it.show(openId: it.critic);
    await it.press('edit');
    await tester.enterText(it.body, 'one');
    final field = tester.widget<TextField>(it.body);
    await it.press('list');
    expect(field.controller!.text, '- one');
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '- one\n',
        selection: TextSelection.collapsed(offset: 6),
      ),
    );
    await tester.pump();
    expect(field.controller!.text, '- one\n- ');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(field.controller!.text, '- one\n- ****');
    expect(field.controller!.selection.baseOffset, 10);
    // Still writing, and kept without another key.
    expect(field.focusNode!.hasFocus, isTrue);
    await it.pause();
    expect(it.notes.byId(it.critic)!.body, '- one\n- ****');
  }, variant: onWindows);
}
