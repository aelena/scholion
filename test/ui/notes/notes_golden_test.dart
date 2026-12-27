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

    testWidgets('phone, $theme', (tester) async {
      final it = NotesRobot(tester);
      await it.fill();
      await it.show(size: phone, brightness: brightness, pixelRatio: 2);
      await matches('notes_phone_$theme');
      await it.press('Reading without a verdict');
      await matches('note_phone_$theme');
    }, variant: onAndroid);
  }
}
