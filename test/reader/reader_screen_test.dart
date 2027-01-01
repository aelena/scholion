import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:scholion/data/reading_position.dart';
import 'package:scholion/ui/reader/contents_pane.dart';

import '../ui/library_harness.dart';
import 'locked_pdf.dart';
import 'reader_harness.dart';
import 'sample_pdf.dart';

/// The reader on a real PDF, drawn by the real PDFium.
void main() {
  late Directory folder;
  late File book;
  late File bare;
  setUpAll(() async {
    folder = Directory.systemTemp.createTempSync('scholion');
    book = File('${folder.path}/book.pdf')
      ..writeAsBytesSync((await SamplePdf.build()).bytes);
    bare = File('${folder.path}/bare.pdf')
      ..writeAsBytesSync((await SamplePdf.build(hasOutline: false)).bytes);
  });
  tearDownAll(() => folder.deleteSync(recursive: true));

  void test(
    String name,
    Future<void> Function(ReaderRobot reader) body, {
    TargetPlatformVariant on = onWindows,
    File Function()? file,
  }) => testWidgets(name, (tester) async {
    final reader = ReaderRobot(tester, file?.call() ?? book);
    await body(reader);
    await reader.close();
  }, variant: on);

  Finder inContents(String title) => find.descendant(
    of: find.byType(ContentsPane),
    matching: find.text(title),
  );

  group('links in a printed table of contents', () {
    for (final (line, (name, page)) in [
      ('a direct destination', SamplePdf.pageOf(0)),
      ('a named destination', SamplePdf.pageOf(1)),
      ('an action', SamplePdf.pageOf(2)),
      ('an action with a named destination', SamplePdf.pageOf(3)),
    ].indexed) {
      test('$name leads to its page, and back', (reader) async {
        await reader.open();
        await reader.pressPage(1, 100, SamplePdf.linkLine(line));
        expect(find.text('$page / 21'), findsOneWidget);
        // Its first line is in sight, clear of the title above.
        final top = reader.onPage(page, 0, 0).dy;
        expect(top, inInclusiveRange(70, 80));

        await reader.press('back to page 1');
        expect(find.text('1 / 21'), findsOneWidget);
        expect(find.textContaining('back to'), findsNothing);
      });
    }

    test('beside a link nothing happens', (reader) async {
      await reader.open();
      await reader.pressPage(1, 30, SamplePdf.linkLine(1));
      expect(find.text('1 / 21'), findsOneWidget);
    });

    test('web addresses open outside, programs never', (reader) async {
      await reader.open();
      await reader.pressPage(1, 100, SamplePdf.linkLine(4));
      await reader.pressPage(1, 100, SamplePdf.linkLine(5));
      expect(reader.opened, [Uri.parse('https://example.org/essays')]);
      expect(find.text('1 / 21'), findsOneWidget);
    });
  });

  group('the contents pane', () {
    test('opens beside the page and closes again', (reader) async {
      await reader.open();
      final before = reader.controller.viewSize.width;
      await reader.press('contents');
      expect(inContents('Of the Mind'), findsOneWidget);
      expect(reader.controller.viewSize.width, lessThan(before));
      await reader.press('contents');
      expect(find.byType(ContentsPane), findsNothing);
      expect(reader.controller.viewSize.width, before);
    });

    test('keeps the place when it opens and closes', (reader) async {
      await reader.open(size: const Size(1000, 800));
      await reader.pressPage(1, 100, SamplePdf.linkLine(2));
      await reader.press('contents');
      expect(find.text('12 / 21'), findsOneWidget);
      await reader.press('contents');
      expect(find.text('12 / 21'), findsOneWidget);
      expect(reader.onPage(12, 0, 0).dy, closeTo(76, 12));
    });

    test('leads to an essay and to a section inside a page', (reader) async {
      await reader.open();
      await reader.press('contents');
      expect(inContents('Of Studies'), findsNothing);
      await reader.press('+');
      await reader.press('Of Studies');
      expect(find.text('7 / 21'), findsOneWidget);
      // The mark before "Of Studies" is now the first closed one.
      await reader.press('+');
      await reader.press('Of Expert Men');
      expect(find.text('7 / 21'), findsOneWidget);
      expect(reader.onPage(7, 0, SamplePdf.sectionTop - 30).dy, closeTo(76, 2));
      await reader.press('back to page 7');
      await reader.press('back to page 1');
      expect(find.text('1 / 21'), findsOneWidget);
    });

    test('follows the reading', (reader) async {
      await reader.open(start: const PdfPosition(pageIndex: 18, y: 0.5));
      await reader.press('contents');
      TextDecoration? line(String title) =>
          reader.tester.widget<Text>(inContents(title)).style!.decoration;
      expect(line('Of Friendship'), TextDecoration.underline);
      expect(line('Of Gardens'), isNull);
      final mouse = await reader.grabScrollBar(-150);
      await mouse.up();
      await reader.settle();
      expect(line('Of Friendship'), isNull);
      expect(line('Of Gardens'), TextDecoration.underline);
    });

    test('says so when a book has none', file: () => bare, (reader) async {
      await reader.open();
      await reader.press('contents');
      expect(find.text('This book has no table of contents.'), findsOneWidget);
    });

    test('fills the screen of a phone', on: onAndroid, (reader) async {
      await reader.open(size: phone);
      await reader.tester.tap(find.text('contents'));
      await reader.tester.pumpAndSettle();
      await reader.tester.tap(find.text('Of the World'));
      await reader.tester.pumpAndSettle();
      await reader.settle();
      expect(find.byType(ContentsPane), findsNothing);
      expect(find.text('12 / 21'), findsOneWidget);
    });
  });

  group('the scroll bar', () {
    test('can be grabbed, and shows the page while held', (reader) async {
      await reader.open();
      final start = reader.tester.getRect(ReaderRobot.scrollBar);
      final mouse = await reader.grabScrollBar(300);
      final held = reader.tester.getRect(ReaderRobot.scrollBar);
      // It stays under the hand.
      expect(held.center.dy - start.center.dy, closeTo(300, 1));
      final page = reader.controller.pageNumber!;
      expect(page, inInclusiveRange(7, 11));
      expect(find.text('$page'), findsWidgets);
      await mouse.up();
      await reader.settle();
      expect(find.text('$page / 21'), findsOneWidget);
    });

    test('reaches both ends and goes no further', (reader) async {
      await reader.open();
      var mouse = await reader.grabScrollBar(5000);
      await mouse.up();
      await reader.settle();
      expect(find.text('21 / 21'), findsOneWidget);
      expect(reader.onPage(21, 0, SamplePdf.height).dy, closeTo(828, 2));
      mouse = await reader.grabScrollBar(-5000);
      await mouse.up();
      await reader.settle();
      expect(find.text('1 / 21'), findsOneWidget);
      expect(reader.onPage(1, 0, 0).dy, closeTo(76, 1));
    });

    test('goes where the track beside it is pressed', (reader) async {
      await reader.open();
      await reader.wake();
      final bar = reader.tester.getRect(ReaderRobot.scrollBar);
      await reader.tester.tapAt(Offset(bar.center.dx, 76 + 752 / 2));
      await reader.settle();
      expect(reader.controller.pageNumber, inInclusiveRange(10, 12));
    });

    test('still works after zooming in', (reader) async {
      await reader.open();
      await reader.press('larger');
      await reader.press('larger');
      final mouse = await reader.grabScrollBar(5000);
      await mouse.up();
      await reader.settle();
      expect(find.text('21 / 21'), findsOneWidget);
    });
  });

  group('the place', () {
    test('is kept while reading and restored', (reader) async {
      await reader.open();
      final mouse = await reader.grabScrollBar(300);
      await mouse.up();
      await reader.tester.pump(const Duration(seconds: 2));
      final kept = reader.kept.last as PdfPosition;
      await reader.close();

      await reader.open(start: kept, size: const Size(1100, 700));
      final now = reader.kept;
      await reader.close();
      expect((now.last as PdfPosition).pageIndex, kept.pageIndex);
      expect((now.last as PdfPosition).y, closeTo(kept.y, 0.01));
    });

    test('includes the zoom', (reader) async {
      await reader.open();
      await reader.press('larger');
      await reader.close();
      expect((reader.kept.last as PdfPosition).zoom, closeTo(1.2, 0.001));
      await reader.open(start: reader.kept.last);
      expect(reader.controller.currentZoom, closeTo(1.2, 0.001));
    });

    test('beyond the end of the file opens the last page', (reader) async {
      await reader.open(start: const PdfPosition(pageIndex: 900, y: 1));
      expect(find.text('21 / 21'), findsOneWidget);
    });
  });

  test('a link opens it at a page, with the way back', (reader) async {
    const start = PdfPosition(pageIndex: 2, y: 0);
    await reader.open(start: start, page: 9);
    expect(find.text('9 / 21'), findsOneWidget);
    await reader.press('back to page 3');
    expect(find.text('3 / 21'), findsOneWidget);
  });

  test('a page that is not there opens the last one', (reader) async {
    await reader.open(page: 900);
    expect(find.text('21 / 21'), findsOneWidget);
  });

  test('the words fade after a rest and come back', (reader) async {
    await reader.open();
    double opacity() => reader.tester
        .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
        .map((fade) => fade.opacity)
        .reduce((a, b) => a > b ? a : b);
    expect(opacity(), 1);
    await reader.tester.pump(const Duration(seconds: 4));
    expect(opacity(), 0);
    await reader.wake();
    expect(opacity(), 1);
  });

  test('works by keyboard', (reader) async {
    await reader.open();
    Future<void> press(LogicalKeyboardKey key, {bool control = false}) async {
      if (control) {
        await reader.tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      }
      await reader.tester.sendKeyEvent(key);
      if (control) {
        await reader.tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      }
      await reader.settle();
    }

    final top = reader.controller.visibleRect.top;
    await press(LogicalKeyboardKey.pageDown);
    // Less than a window, so no line is skipped.
    expect(reader.controller.visibleRect.top - top, closeTo(900 * 0.85, 1));
    await press(LogicalKeyboardKey.end);
    expect(find.text('21 / 21'), findsOneWidget);

    await press(LogicalKeyboardKey.keyG, control: true);
    await reader.tester.enterText(find.byType(TextField), '99');
    await reader.tester.testTextInput.receiveAction(TextInputAction.done);
    await reader.settle();
    expect(find.text('Write a number from 1 to 21.'), findsOneWidget);
    await reader.tester.enterText(find.byType(TextField), '12');
    await reader.tester.testTextInput.receiveAction(TextInputAction.done);
    await reader.tester.pump(const Duration(seconds: 1));
    await reader.settle();
    expect(find.text('12 / 21'), findsOneWidget);

    await press(LogicalKeyboardKey.keyT, control: true);
    expect(find.byType(ContentsPane), findsOneWidget);
  });

  test('finds words from the current page on', (reader) async {
    await reader.open(start: const PdfPosition(pageIndex: 9, y: 0.5));
    await reader.press('find');
    await reader.tester.enterText(find.byType(TextField), 'Of Gardens');
    await reader.tester.pump(const Duration(seconds: 1));
    // Once in the printed contents and once above the essay.
    await reader.untilShown('2 / 2');
    expect(find.text('12 / 21'), findsOneWidget);
    await reader.press('next');
    expect(find.text('1 / 21'), findsOneWidget);
    await reader.press('close');
    await reader.press('back to page 10');
    expect(find.text('10 / 21'), findsOneWidget);
  });

  test('shows a whole page and the full width', (reader) async {
    await reader.open();
    await reader.press('whole page');
    final top = reader.onPage(1, 0, 0).dy;
    final bottom = reader.onPage(1, 0, SamplePdf.height).dy;
    expect(top, greaterThanOrEqualTo(0));
    expect(bottom, lessThanOrEqualTo(900));
    await reader.press('full width');
    expect(reader.controller.currentZoom, 1);
  });

  testWidgets('a locked book asks until the password fits', (tester) async {
    final locked = File('${folder.path}/locked.pdf')
      ..writeAsBytesSync(lockedPdf);
    final reader = ReaderRobot(tester, locked);
    Future<void> until(Finder finder) async {
      for (var i = 0; i < 40 && finder.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(finder, findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> answer(String password) async {
      await tester.enterText(find.byType(TextField), password);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(seconds: 1));
    }

    await reader.open(waits: false);
    await until(find.byType(TextField));
    await answer('wrong');
    await until(find.text('That password did not open it.'));
    // Giving up leaves a way to try again.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await until(find.text('This book needs its password.'));
    await tester.tap(find.text('try again'));
    await until(find.byType(TextField));
    await answer('bacon');
    await until(find.text('1 / 1'));
    await reader.close();
  }, variant: onWindows);

  testWidgets('a file that is no PDF says so', (tester) async {
    final broken = File('${folder.path}/broken.pdf')
      ..writeAsStringSync('nothing');
    final reader = ReaderRobot(tester, broken);
    await reader.open(waits: false);
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(find.textContaining('could not be opened'), findsOneWidget);
    expect(find.byType(PdfViewer), findsNothing);
    await reader.close();
  }, variant: onWindows);
}
