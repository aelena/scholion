import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'library_harness.dart';

/// Compared on Linux only, where CI draws them. After a deliberate change:
/// `flutter test --update-goldens test/ui/library_golden_test.dart`
void main() {
  Future<void> matches(String name) => expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$name.png'),
  );

  for (final brightness in Brightness.values) {
    final theme = brightness.name;

    testWidgets('wide, $theme', (tester) async {
      await showLibrary(
        tester,
        size: desktop,
        brightness: brightness,
        pixelRatio: 2,
      );
      // The approved dark screen has this book selected.
      if (brightness == Brightness.dark) {
        await tester.tap(find.text('The Principles of Psychology'));
        await tester.pumpAndSettle();
      }
      await matches('library_wide_$theme');
    }, variant: onWindows);

    testWidgets('tablet, $theme', (tester) async {
      await showLibrary(
        tester,
        size: tablet,
        brightness: brightness,
        pixelRatio: 2,
      );
      await matches('library_tablet_$theme');
    }, variant: onAndroid);

    testWidgets('editing, $theme', (tester) async {
      await showLibrary(
        tester,
        size: desktop,
        brightness: brightness,
        pixelRatio: 2,
        notice: sampleNotice,
      );
      await tester.tap(find.text('edit'));
      await tester.pumpAndSettle();
      await matches('library_edit_wide_$theme');
    }, variant: onWindows);

    testWidgets('editing on a phone, $theme', (tester) async {
      await showLibrary(
        tester,
        size: phone,
        brightness: brightness,
        pixelRatio: 2,
        notice: sampleNotice,
      );
      await matches('library_phone_imported_$theme');
      await tester.tap(find.text('The Essays'));
      await tester.pumpAndSettle();
      await matches('library_phone_details_$theme');
      await tester.tap(find.text('edit'));
      await tester.pumpAndSettle();
      await matches('library_phone_edit_$theme');
    }, variant: onAndroid);

    testWidgets('a linked book to add, $theme', (tester) async {
      await showLibrary(
        tester,
        size: phone,
        brightness: brightness,
        pixelRatio: 2,
        notice: sampleOffer,
      );
      await matches('library_phone_offer_$theme');
    }, variant: onAndroid);

    testWidgets('phone, $theme', (tester) async {
      await showLibrary(
        tester,
        size: phone,
        brightness: brightness,
        pixelRatio: 2,
      );
      await matches('library_phone_$theme');
      await tester.tap(find.text('filter'));
      await tester.pumpAndSettle();
      await matches('library_phone_filters_$theme');
    }, variant: onAndroid);
  }
}
