import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/reading_position.dart';

import '../ui/library_harness.dart';
import 'reader_harness.dart';
import 'sample_pdf.dart';

/// Compared on Linux only, where CI draws them. After a deliberate change:
/// `flutter test --update-goldens test/reader/reader_golden_test.dart`
void main() {
  late Directory folder;
  late File book;
  setUpAll(() async {
    folder = Directory.systemTemp.createTempSync('scholion');
    book = File('${folder.path}/book.pdf')
      ..writeAsBytesSync((await SamplePdf.build()).bytes);
  });
  tearDownAll(() => folder.deleteSync(recursive: true));

  Future<void> matches(String name) => expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$name.png'),
  );

  for (final brightness in Brightness.values) {
    final theme = brightness.name;

    testWidgets('wide, $theme', (tester) async {
      final reader = ReaderRobot(tester, book);
      await reader.open(
        start: const ReadingPosition(pageIndex: 6, y: 0.5),
        brightness: brightness,
        pixelRatio: 2,
      );
      await reader.press('contents');
      await reader.press('+');
      final mouse = await reader.grabScrollBar(40);
      await matches('reader_contents_$theme');
      await mouse.up();
      await reader.settle();
      await reader.press('contents');

      await reader.press('find');
      await tester.enterText(find.byType(TextField), 'studies');
      await tester.pump(const Duration(seconds: 1));
      await reader.untilShown('19 / 58');
      await matches('reader_find_$theme');
      await reader.press('close');

      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(seconds: 1));
      await matches('reader_undisturbed_$theme');
      await reader.close();
    }, variant: onWindows);

    testWidgets('phone, $theme', (tester) async {
      final reader = ReaderRobot(tester, book);
      await reader.open(
        start: const ReadingPosition(pageIndex: 6, y: 0.5),
        size: phone,
        brightness: brightness,
        pixelRatio: 2,
      );
      await matches('reader_phone_$theme');
      await tester.tap(find.text('contents'));
      await tester.pumpAndSettle();
      await matches('reader_phone_contents_$theme');
      await reader.close();
    }, variant: onAndroid);
  }
}
