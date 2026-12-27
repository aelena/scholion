import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../library_harness.dart';
import 'graph_harness.dart';

/// Compared on Linux only, where CI draws them. After a deliberate change:
/// `flutter test --update-goldens test/ui/graph/graph_golden_test.dart`
void main() {
  Future<void> matches(String name) => expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$name.png'),
  );

  for (final brightness in Brightness.values) {
    final theme = brightness.name;

    testWidgets('wide, $theme', (tester) async {
      final it = GraphRobot(tester);
      await it.fill();
      await it.show(brightness: brightness, pixelRatio: 2);
      await it.press('contradicts');
      await matches('graph_all_$theme');
      await it.press('manifesting');
      await matches('graph_theme_$theme');
      await it.press('all themes');
      await it.press('list');
      await tester.tap(find.textContaining('My experience').first);
      await tester.pumpAndSettle();
      await matches('graph_list_$theme');
    }, variant: onWindows);

    testWidgets('phone, $theme', (tester) async {
      final it = GraphRobot(tester);
      await it.fill();
      await it.show(size: phone, brightness: brightness, pixelRatio: 2);
      await matches('graph_phone_$theme');
      await it.press('attention');
      await matches('graph_phone_theme_$theme');
    }, variant: onAndroid);
  }
}
