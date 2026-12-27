import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/reading_position.dart';
import 'package:scholion/ui/reader/mark_sheet.dart';
import 'package:scholion/ui/reader/mark_words.dart';
import 'package:scholion/ui/reader/note_editor.dart';
import 'package:scholion/ui/reader/notes_pane.dart';

import '../ui/library_harness.dart';
import 'placed_pdf.dart';
import 'reader_harness.dart';
import 'sample_pdf.dart';

/// Highlights and notes, on a real PDF drawn by the real PDFium.
void main() {
  late Directory folder;
  late File book;
  setUpAll(() async {
    folder = Directory.systemTemp.createTempSync('scholion');
    book = File('${folder.path}/book.pdf')
      ..writeAsBytesSync((await SamplePdf.build()).bytes);
  });
  tearDownAll(() => folder.deleteSync(recursive: true));

  void test(
    String name,
    Future<void> Function(ReaderRobot reader) body, {
    TargetPlatformVariant on = onWindows,
    Size size = const Size(1360, 900),
  }) => testWidgets(name, (tester) async {
    final reader = ReaderRobot(tester, book);
    await reader.open(
      size: size,
      start: const PdfPosition(pageIndex: 6, y: 0.4),
    );
    await body(reader);
    await reader.close();
  }, variant: on);

  Finder dot(String color) => find.bySemanticsLabel(RegExp('(to|in) $color\$'));

  Future<void> tap(ReaderRobot reader, Finder finder) async {
    await reader.tester.tap(finder);
    await reader.tester.pump(const Duration(milliseconds: 400));
    await reader.settle();
  }

  Future<void> key(
    ReaderRobot reader,
    LogicalKeyboardKey key, {
    bool control = false,
  }) async {
    if (control) {
      await reader.tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    }
    await reader.tester.sendKeyEvent(key);
    if (control) await reader.tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await reader.settle();
  }

  /// The third line of the essay on page 7 and some of the fourth.
  Future<void> selectLines(ReaderRobot reader) =>
      reader.select(7, const Offset(56, 156), const Offset(200, 176));
  const selected =
      'is a wisdom without them, and above them, won by observation. Read not '
      'to cont';

  Future<int> count(ReaderRobot reader, String table) async =>
      (await reader.database).db
              .select('SELECT count(*) AS n FROM $table')
              .single['n']
          as int;

  group('highlighting', () {
    test('marks the selected words and keeps them', (reader) async {
      await selectLines(reader);
      expect(find.byType(MarkMenu), findsOneWidget);
      await tap(reader, dot('sage'));
      expect(find.byType(MarkMenu), findsNothing);
      final mark = reader.annotations.all.single;
      expect((mark.text, mark.color), (selected, HighlightColor.sage));
      expect(mark.pdfAnchor!.pageIndex, 6);
      expect(mark.pdfAnchor!.rects, hasLength(2));
      expect(mark.anchor!.suffix, startsWith('radict and confute'));

      await reader.close();
      await reader.open();
      expect(reader.annotations.all.single.anchorJson, mark.anchorJson);
    });

    test('over two pages makes one mark on each', (reader) async {
      await reader.close();
      await reader.open(start: const PdfPosition(pageIndex: 6, y: 1));
      final start = reader.onPage(7, 56, 520);
      final end = reader.onPage(8, 200, 100);
      final scale = reader.controller.layout.pageLayouts[6].width / 420;
      await reader.select(
        7,
        const Offset(56, 520),
        Offset(
          56 + (end.dx - start.dx) / scale,
          520 + (end.dy - start.dy) / scale,
        ),
      );
      await tap(reader, dot('ochre'));
      expect(reader.annotations.all.map((it) => it.pdfAnchor!.pageIndex), [
        6,
        7,
      ]);
      // One press made both, so one step takes both back.
      await key(reader, LogicalKeyboardKey.keyZ, control: true);
      expect(reader.annotations.all, isEmpty);
    });

    test('works by keyboard', (reader) async {
      await selectLines(reader);
      await key(reader, LogicalKeyboardKey.digit4);
      expect(reader.annotations.all.single.color, HighlightColor.rose);
      await selectLines(reader);
      await key(reader, LogicalKeyboardKey.escape);
      expect(find.byType(MarkMenu), findsNothing);
      await key(reader, LogicalKeyboardKey.keyH);
      expect(reader.annotations.all, hasLength(1));
    });

    test('a pressed highlight changes colour, undone and redone', (
      reader,
    ) async {
      await selectLines(reader);
      await tap(reader, dot('ochre'));
      await reader.pressPage(7, 80, 156);
      await tap(reader, dot('slate'));
      HighlightColor? color() => reader.annotations.all.single.color;
      expect(color(), HighlightColor.slate);
      await key(reader, LogicalKeyboardKey.keyZ, control: true);
      expect(color(), HighlightColor.ochre);
      await key(reader, LogicalKeyboardKey.keyY, control: true);
      expect(color(), HighlightColor.slate);
      // Beside it, a press puts the words away.
      await reader.pressPage(7, 20, 400);
      expect(find.byType(MarkMenu), findsNothing);
    });

    test('a double click selects one word, which can be copied', (
      reader,
    ) async {
      String? copied;
      reader.tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      final word = reader.onPage(7, 100, 156);
      await reader.tester.tapAt(word);
      await reader.tester.pump(const Duration(milliseconds: 80));
      await reader.tester.tapAt(word);
      await reader.tester.pump(const Duration(milliseconds: 400));
      await reader.settle();
      await tap(reader, find.text('copy'));
      expect(copied, 'wisdom');
    });
  });

  group('notes', () {
    test('are written beside the page and kept at every pause', (reader) async {
      await selectLines(reader);
      await tap(reader, find.text('note'));
      expect(find.byType(NotesPane), findsOneWidget);
      await reader.tester.enterText(find.byType(TextField), 'Suspend');
      await reader.tester.pump(const Duration(seconds: 2));
      expect(reader.annotations.all.single.note, 'Suspend');
      // Letters belong to the text, not to the highlight.
      await reader.tester.enterText(find.byType(TextField), 'Suspend, look');
      await tap(reader, find.text('done'));
      expect(find.byType(NoteEditor), findsNothing);
      expect(reader.annotations.all.single.note, 'Suspend, look');

      // All of the writing is one step, and the highlight another.
      await key(reader, LogicalKeyboardKey.keyZ, control: true);
      expect(reader.annotations.all.single.note, isNull);
      await key(reader, LogicalKeyboardKey.keyZ, control: true);
      expect(reader.annotations.all, isEmpty);
    });

    test('closing the list in the middle keeps the note and the keys', (
      reader,
    ) async {
      await selectLines(reader);
      await tap(reader, find.text('note'));
      await reader.tester.enterText(find.byType(TextField), 'Half');
      await reader.press('notes');
      expect(find.byType(NotesPane), findsNothing);
      expect(reader.annotations.all.single.note, 'Half');
      await key(reader, LogicalKeyboardKey.keyZ, control: true);
      expect(reader.annotations.all.single.note, isNull);
    });

    test('are kept when the reader closes in the middle', (reader) async {
      await selectLines(reader);
      await tap(reader, find.text('note'));
      await reader.tester.enterText(find.byType(TextField), 'Half a thou');
      await reader.close();
      await reader.open();
      expect(reader.annotations.all.single.note, 'Half a thou');
    });

    test('the list leads to a highlight far away', (reader) async {
      await selectLines(reader);
      await tap(reader, dot('ochre'));
      await key(reader, LogicalKeyboardKey.end);
      await reader.press('notes');
      await tap(reader, find.text('“$selected”'));
      expect(find.text('7 / 21'), findsOneWidget);
      expect(find.byType(MarkMenu), findsOneWidget);
      expect(find.text('back to page 21'), findsOneWidget);
    });

    test('an empty list says how to begin', (reader) async {
      await reader.press('notes');
      expect(find.textContaining('Nothing marked yet'), findsOneWidget);
    });
  });

  test('a note is deleted without its highlight', (reader) async {
    await selectLines(reader);
    await tap(reader, find.text('note'));
    await reader.tester.enterText(find.byType(TextField), 'Whose?');
    await tap(reader, find.text('done'));
    await reader.pressPage(7, 80, 156);
    await tap(reader, find.text('delete note').first);
    expect(reader.annotations.all.single.note, isNull);
    expect(reader.annotations.all.single.text, selected);
    expect(find.text('Note deleted.'), findsOneWidget);
    await tap(reader, find.text('undo'));
    expect(reader.annotations.all.single.note, 'Whose?');
  });

  test('a deletion can be undone for ten seconds', (reader) async {
    await selectLines(reader);
    await tap(reader, dot('ochre'));
    await reader.pressPage(7, 80, 156);
    await tap(reader, find.text('delete'));
    expect(reader.annotations.all, isEmpty);
    expect(await count(reader, 'tombstones'), 1);
    await tap(reader, find.text('undo'));
    expect(reader.annotations.all.single.text, selected);
    expect(await count(reader, 'tombstones'), 0);

    await reader.pressPage(7, 80, 156);
    await key(reader, LogicalKeyboardKey.delete);
    expect(find.text('Highlight deleted.'), findsOneWidget);
    await reader.tester.pump(const Duration(seconds: 11));
    expect(find.text('Highlight deleted.'), findsNothing);
    expect(await count(reader, 'annotations'), 0);
  });

  test('on a phone a highlight has its own sheet', on: onAndroid, size: phone, (
    reader,
  ) async {
    await reader.tester.longPressAt(reader.onPage(7, 100, 156));
    await reader.tester.pump(const Duration(milliseconds: 400));
    await reader.settle();
    await tap(reader, dot('ochre'));
    expect(reader.annotations.all.single.text, 'wisdom');
    await reader.pressPage(7, 100, 156);
    expect(find.byType(MarkSheet), findsOneWidget);
    await tap(reader, find.text('note'));
    await reader.tester.enterText(find.byType(TextField), 'Whose?');
    await tap(reader, find.text('done'));
    expect(find.text('Whose?'), findsOneWidget);
    await tap(reader, find.text('delete note'));
    expect(reader.annotations.all.single.note, isNull);
    expect(find.text('delete note'), findsNothing);
    await tap(reader, find.text('colour'));
    await tap(reader, dot('rose'));
    expect(find.text('rose, p. 7'), findsOneWidget);
    await tap(reader, find.text('delete'));
    expect(reader.annotations.all, isEmpty);
  });

  group('the place of a highlight', () {
    for (final (name, page) in [
      ('plain', const PlacedPdf()),
      ('cropped', const PlacedPdf(isCropped: true)),
      for (final quarters in [1, 2, 3])
        (
          'turned_${quarters * 90}',
          PlacedPdf(quarters: quarters, isCropped: true),
        ),
    ]) {
      testWidgets('on a $name page of two columns', (tester) async {
        final file = File('${folder.path}/$name.pdf')
          ..writeAsBytesSync(page.build());
        final reader = ReaderRobot(tester, file);
        await reader.open(size: const Size(700, 900));
        await reader.select(
          1,
          Offset(PlacedPdf.leftColumn + 1, PlacedPdf.line(1) - 4),
          Offset(PlacedPdf.leftColumn + 50, PlacedPdf.line(2) - 4),
        );
        await tap(reader, dot('ochre'));
        final mark = reader.annotations.all.single;
        // Nothing from the column beside it.
        expect(mark.text, startsWith('to be tasted others'));
        expect(mark.text, isNot(contains('man')));

        // The corner where the second line starts, as the spec stores it.
        final corner = page.stored(PlacedPdf.leftColumn, PlacedPdf.line(1));
        final first = mark.pdfAnchor!.rects.first;
        final corners = [
          for (final point in [
            first.topLeft,
            first.topRight,
            first.bottomLeft,
            first.bottomRight,
          ])
            (Offset(corner.$1, corner.$2) - point).distance,
        ]..sort();
        expect(corners.first, lessThan(0.012));
        expect(mark.pdfAnchor!.rects, hasLength(2));
        if (Platform.isLinux) {
          await tester.pump(const Duration(seconds: 4));
          await tester.pump(const Duration(seconds: 1));
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/mark_place_$name.png'),
          );
        }
        await reader.close();
      }, variant: onWindows);
    }
  });
}
