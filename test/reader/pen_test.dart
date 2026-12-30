import 'dart:io';
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/features/reading/handwriting.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/ink.dart';
import 'package:scholion/data/reading_position.dart';
import 'package:scholion/ui/reader/ink_preview.dart';
import 'package:scholion/ui/reader/mark_words.dart';
import 'package:scholion/ui/reader/pen_tools.dart';

import '../ui/library_harness.dart';
import 'placed_pdf.dart';
import 'reader_harness.dart';
import 'sample_pdf.dart';

/// The pen on a real PDF, with the events that a pen, a finger and a palm send.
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
  }) => testWidgets(name, (tester) async {
    final reader = ReaderRobot(tester, book);
    await reader.open(start: const PdfPosition(pageIndex: 6, y: 0.4));
    await reader.press('pen');
    await body(reader);
    await reader.close();
  }, variant: on);

  /// The time of the pointers' own clock.
  var clock = Duration.zero;

  /// Far from the numbers that the taps of a test get.
  var pointer = 900;
  setUp(() => clock = const Duration(minutes: 1));
  Duration tick([int millis = 8]) => clock += Duration(milliseconds: millis);

  /// Draws through [points] of page [page], in PDF points from its top left.
  Future<void> draw(
    ReaderRobot reader,
    List<Offset> points, {
    int page = 7,
    PointerDeviceKind kind = PointerDeviceKind.stylus,
    double Function(int index)? pressure,
  }) async {
    final places = [
      for (final point in points) reader.onPage(page, point.dx, point.dy),
    ];
    final pen = TestPointer(++pointer, kind);
    void send(PointerEvent event) => reader.tester.binding.handlePointerEvent(
      event is PointerUpEvent
          ? event
          : event.copyWith(
              pressure: pressure?.call(places.indexOf(event.position)) ?? 0.3,
              pressureMin: 0,
              pressureMax: 1,
            ),
    );
    send(pen.down(places.first, timeStamp: tick()));
    for (final place in places.skip(1)) {
      send(pen.move(place, timeStamp: tick()));
      await reader.tester.pump(const Duration(milliseconds: 8));
    }
    send(pen.up(timeStamp: tick()));
    await reader.settle();
  }

  Finder dot(PenColor color) => find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        widget.properties.label == 'Write in ${color.name}',
  );

  const line = [Offset(100, 300), Offset(150, 310), Offset(200, 300)];
  List<InkStroke> strokesOf(Annotation mark) => decodeInk(mark.ink!)!;

  test('draws, and keeps each stroke when the pen is lifted', (reader) async {
    await draw(reader, line, pressure: (i) => 0.2 + i * 0.1);
    final mark = reader.annotations.all.single;
    expect((mark.kind, mark.pdfAnchor!.pageIndex), (AnnotationKind.ink, 6));
    final points = strokesOf(mark).single.points;
    expect(points, hasLength(3));
    expect(points.first.x, closeTo(100 / SamplePdf.width, 1e-4));
    expect(points.first.y, closeTo(300 / SamplePdf.height, 1e-4));
    expect([for (final point in points) point.pressure], [0.2, 0.3, 0.4]);
    expect([for (final point in points) point.millis], [0, 8, 16]);

    // As after a crash: nothing was closed or told to save.
    final rows = (await reader.database).db.select(
      'SELECT a.ink_ref, i.payload FROM annotations a '
      'JOIN ink i ON i.annotation_id = a.id',
    );
    expect(
      rows.single['ink_ref'],
      'ink/${ReaderRobot.book.id}/${mark.id}.json.gz',
    );
    expect(
      decodeInk(rows.single['payload'] as Uint8List)!.single.points,
      points,
    );
  });

  test('strokes with short pauses are one piece, undone one by one', (
    reader,
  ) async {
    await draw(reader, line);
    tick(1500);
    await draw(reader, [for (final at in line) at + const Offset(0, 20)]);
    expect(reader.annotations.all, hasLength(1));
    tick(2500);
    await draw(reader, [for (final at in line) at + const Offset(0, 40)]);
    expect(reader.annotations.all, hasLength(2));
    int count() => reader.annotations.all.fold(
      0,
      (sum, mark) => sum + strokesOf(mark).length,
    );
    for (final left in [2, 1, 0]) {
      await reader.tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await reader.tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await reader.tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await reader.settle();
      expect(count(), left);
    }
  });

  test('a finger scrolls and does not draw', (reader) async {
    final top = reader.controller.visibleRect.top;
    await reader.tester.dragFrom(
      const Offset(600, 600),
      const Offset(0, -200),
      kind: PointerDeviceKind.touch,
    );
    await reader.settle();
    expect(reader.controller.visibleRect.top, greaterThan(top + 100));
    expect(reader.annotations.all, isEmpty);
  });

  test('a palm neither draws nor moves the page', (reader) async {
    final binding = reader.tester.binding;
    Future<void> press(TestPointer palm, Duration Function() time) async {
      binding.handlePointerEvent(
        palm.down(const Offset(700, 700), timeStamp: time()),
      );
      for (var i = 1; i <= 10; i++) {
        binding.handlePointerEvent(
          palm.move(Offset(700, 700 - i * 20), timeStamp: time()),
        );
        await reader.tester.pump(const Duration(milliseconds: 8));
      }
    }

    final before = reader.controller.value.clone();
    // The palm comes down before the pen touches, which only hovers yet.
    final pen = TestPointer(9, PointerDeviceKind.stylus);
    binding.handlePointerEvent(
      pen.hover(reader.onPage(7, 100, 300), timeStamp: tick()),
    );
    final early = TestPointer(3);
    await press(early, tick);
    binding.handlePointerEvent(early.up(timeStamp: tick()));
    await reader.settle();
    expect(reader.controller.value, before);

    // Another comes down while the pen writes.
    binding.handlePointerEvent(
      pen.down(reader.onPage(7, 100, 300), timeStamp: tick()),
    );
    final late = TestPointer(4);
    await press(late, tick);
    binding
      ..handlePointerEvent(
        pen.move(reader.onPage(7, 150, 300), timeStamp: tick()),
      )
      ..handlePointerEvent(pen.up(timeStamp: tick()))
      ..handlePointerEvent(late.up(timeStamp: tick()));
    await reader.settle();
    expect(reader.controller.value, before);
    expect(strokesOf(reader.annotations.all.single), hasLength(1));
  });

  test('a page already moving under a palm stops for the pen', (reader) async {
    final binding = reader.tester.binding;
    final palm = TestPointer(3);
    binding.handlePointerEvent(
      palm.down(const Offset(700, 700), timeStamp: tick()),
    );
    var y = 700.0;
    Future<void> slide() async {
      for (var i = 0; i < 6; i++) {
        binding.handlePointerEvent(
          palm.move(Offset(700, y -= 10), timeStamp: tick()),
        );
        await reader.tester.pump(const Duration(milliseconds: 8));
      }
    }

    await slide();
    final pen = TestPointer(9, PointerDeviceKind.stylus);
    binding.handlePointerEvent(
      pen.down(const Offset(600, 400), timeStamp: tick()),
    );
    final before = reader.controller.value.clone();
    await slide();
    expect(reader.controller.value, before);
    binding
      ..handlePointerEvent(pen.up(timeStamp: tick()))
      ..handlePointerEvent(palm.up(timeStamp: tick()));
    await reader.settle();
  });

  test('the other end of the pen erases a stroke', (reader) async {
    await draw(reader, line);
    await draw(reader, [for (final at in line) at + const Offset(0, 40)]);
    await draw(reader, const [
      Offset(150, 290),
      Offset(150, 325),
    ], kind: PointerDeviceKind.invertedStylus);
    final left = strokesOf(reader.annotations.all.single).single;
    expect(left.points.first.y, closeTo(340 / SamplePdf.height, 1e-4));
    await draw(reader, const [
      Offset(150, 330),
      Offset(150, 365),
    ], kind: PointerDeviceKind.invertedStylus);
    expect(reader.annotations.all, isEmpty);
  });

  for (final kind in [PointerDeviceKind.stylus, PointerDeviceKind.mouse]) {
    test('the eraser takes away what a ${kind.name} touches', (reader) async {
      await draw(reader, line);
      await draw(reader, [for (final at in line) at + const Offset(0, 40)]);
      await reader.press('erase');
      const across = [Offset(150, 290), Offset(150, 325)];
      await draw(reader, across, kind: kind);
      final left = strokesOf(reader.annotations.all.single).single;
      expect(left.points.first.y, closeTo(340 / SamplePdf.height, 1e-4));
      reader.annotations.undo();
      expect(strokesOf(reader.annotations.all.single), hasLength(2));

      // Choosing a colour takes the pen again.
      await reader.wake();
      await reader.tester.tap(dot(PenColor.slate));
      await reader.settle();
      await draw(reader, across, kind: kind);
      expect(strokesOf(reader.annotations.all.single), hasLength(3));

      // So does putting it away.
      await reader.press('erase');
      await reader.press('pen');
      await reader.press('pen');
      await draw(reader, across, kind: kind);
      expect(strokesOf(reader.annotations.all.single), hasLength(4));
    });
  }

  test('put away, the pen selects and ink can be pressed', (reader) async {
    await draw(reader, line);
    await reader.press('pen');
    await reader.pressPage(7, 150, 303);
    expect(find.byType(MarkMenu), findsOneWidget);
    await reader.press('notes');
    expect(find.text('pen, p. 7'), findsOneWidget);
    expect(find.byType(InkPreview), findsOneWidget);
    await reader.press('delete');
    expect(find.text('Ink deleted.'), findsOneWidget);
    expect(reader.annotations.all, isEmpty);
    await reader.press('undo');
    expect(strokesOf(reader.annotations.all.single), hasLength(1));
  });

  test('writes in the colour and width that were chosen', (reader) async {
    await draw(reader, line);
    await reader.wake();
    await reader.tester.tap(dot(PenColor.rose));
    await reader.settle();
    expect(reader.keptPen!.color, PenColor.rose);
    final slider = find.byType(PenWidthSlider);
    await reader.tester.timedDrag(
      slider,
      const Offset(200, 0),
      const Duration(milliseconds: 200),
    );
    await reader.settle();
    expect(reader.keptPen!.width, closeTo(Pen.thickest, 1e-9));
    await draw(reader, [for (final at in line) at + const Offset(0, 40)]);
    final [first, second] = strokesOf(reader.annotations.all.single);
    expect((first.color, first.width), ('ink', InkStroke.normalWidth));
    expect(second.color, 'rose');
    expect(second.width, closeTo(Pen.thickest, 1e-6));

    await reader.tester.tapAt(
      reader.tester.getTopLeft(slider) + const Offset(1, 20),
    );
    await reader.settle();
    expect(reader.keptPen!.width, closeTo(Pen.thinnest, 1e-9));
    await reader.press('pen');
    expect(slider, findsNothing);
  });

  test('the slider listens to the keyboard', (reader) async {
    Focus.of(
      reader.tester.element(
        find.descendant(
          of: find.byType(PenWidthSlider),
          matching: find.byType(GestureDetector),
        ),
      ),
    ).requestFocus();
    await reader.settle();
    await reader.tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await reader.settle();
    final thicker = reader.keptPen!.width;
    expect(thicker, greaterThan(InkStroke.normalWidth));
    await reader.tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await reader.settle();
    expect(reader.keptPen!.width, closeTo(InkStroke.normalWidth, 1e-9));
  });

  test('pressed ink takes another colour, in one step', (reader) async {
    await draw(reader, line);
    await draw(reader, [for (final at in line) at + const Offset(0, 40)]);
    await reader.press('pen');
    await reader.pressPage(7, 150, 303);
    await reader.tester.tap(dot(PenColor.sage));
    await reader.settle();
    Iterable<String> colors() =>
        strokesOf(reader.annotations.all.single).map((stroke) => stroke.color);
    expect(colors(), ['sage', 'sage']);
    reader.annotations.undo();
    expect(colors(), ['ink', 'ink']);
  });

  testWidgets('handwriting is copied as words where it can be read', (
    tester,
  ) async {
    final recogniser = FakeRecogniser('weigh and consider');
    Handwriting.recogniser = recogniser;
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
    addTearDown(() {
      Handwriting.recogniser = null;
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    final reader = ReaderRobot(tester, book);
    await reader.open(start: const PdfPosition(pageIndex: 6, y: 0.4));
    await reader.press('pen');
    await draw(reader, line);
    await reader.press('pen');
    await reader.pressPage(7, 150, 303);
    await reader.press('copy text');
    expect(copied, recogniser.words);
    expect(find.text('Copied “${recogniser.words}”.'), findsOneWidget);
    // Upright, in 96ths of an inch on a sheet of A4.
    final stroke = recogniser.sent!.single;
    expect(stroke[0], closeTo(100 / SamplePdf.width * 794, 0.1));
    expect(stroke[1], closeTo(300 / SamplePdf.width * 794, 0.1));

    recogniser.words = null;
    await reader.pressPage(7, 150, 303);
    await reader.press('copy text');
    expect(find.text('No words could be read.'), findsOneWidget);
    await reader.close();
  }, variant: onWindows);

  test('leaving in the middle of a stroke keeps it', (reader) async {
    final pen = TestPointer(9, PointerDeviceKind.stylus);
    reader.tester.binding
      ..handlePointerEvent(
        pen.down(reader.onPage(7, 100, 300), timeStamp: tick()),
      )
      ..handlePointerEvent(
        pen.move(reader.onPage(7, 150, 300), timeStamp: tick()),
      );
    await reader.press('pen');
    expect(reader.annotations.all, hasLength(1));
    reader.tester.binding.handlePointerEvent(pen.up(timeStamp: tick()));
  });

  for (final (name, page) in [
    ('plain', const PlacedPdf()),
    for (final quarters in [1, 2, 3])
      (
        'turned_${quarters * 90}',
        PlacedPdf(quarters: quarters, isCropped: true),
      ),
  ]) {
    testWidgets('ink stays in its place on a $name page', (tester) async {
      final file = File('${folder.path}/$name.pdf')
        ..writeAsBytesSync(page.build());
      final reader = ReaderRobot(tester, file);
      await reader.open(size: const Size(700, 900));
      await reader.press('pen');
      // An arrow under the second line, pointing at its start.
      const points = [
        Offset(140, 130),
        Offset(90, 125),
        Offset(44, 109),
        Offset(50, 122),
      ];
      await draw(reader, points, page: 1);
      final drawn = strokesOf(reader.annotations.all.single).single.points;
      for (final (index, point) in points.indexed) {
        final (x, y) = page.stored(point.dx, point.dy);
        expect(drawn[index].x, closeTo(x, 1e-4));
        expect(drawn[index].y, closeTo(y, 1e-4));
      }
      if (Platform.isLinux) {
        await reader.press('notes');
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/ink_place_$name.png'),
        );
      }
      await reader.close();
    }, variant: onWindows);
  }

  for (final brightness in Brightness.values) {
    for (final (name, size) in [
      ('pen_colours', const Size(1360, 900)),
      ('pen_colours_phone', const Size(360, 780)),
    ]) {
      testWidgets('$name, ${brightness.name}', (tester) async {
        final reader = ReaderRobot(tester, book);
        await reader.open(
          start: PdfPosition(pageIndex: 6, y: size.width > 1000 ? 0.4 : 0.1),
          size: size,
          brightness: brightness,
          pixelRatio: 2,
          pen: const Pen(color: PenColor.sage, width: 0.006),
        );
        // Each colour once, from the thinnest pen to the thickest.
        for (final color in PenColor.values) {
          final y = 280.0 + 22 * color.index;
          reader.annotations.addStroke(
            6,
            InkStroke(
              points: [
                for (var i = 0; i < 60; i++)
                  (
                    x: (120 + i * 3) / SamplePdf.width,
                    y: (y + 5 * math.sin(i / 3)) / SamplePdf.height,
                    pressure: 0.4,
                    millis: i * 4,
                  ),
              ],
              color: color.name,
              width:
                  Pen.thinnest *
                  math.pow(Pen.thickest / Pen.thinnest, color.index / 4),
            ),
            start: tick(),
            end: tick(),
          );
        }
        await reader.press('pen');
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/${name}_${brightness.name}.png'),
        );
        await reader.close();
      }, variant: onWindows);
    }

    final theme = brightness.name;
    testWidgets('writing, $theme', (tester) async {
      final reader = ReaderRobot(tester, book);
      await reader.open(
        start: const PdfPosition(pageIndex: 6, y: 0.4),
        brightness: brightness,
        pixelRatio: 2,
      );
      await reader.press('pen');
      // A brace beside the text, and a wave with changing pressure.
      await draw(reader, const [
        Offset(366, 110),
        Offset(374, 116),
        Offset(374, 180),
        Offset(382, 190),
        Offset(374, 200),
        Offset(374, 256),
        Offset(366, 264),
      ]);
      tick(3000);
      await draw(reader, [
        for (var i = 0; i < 60; i++)
          Offset(386 + i * 0.45, 190 + 7 * math.sin(i / 4)),
      ], pressure: (i) => 0.1 + 0.6 * (i / 60));
      await reader.press('notes');
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/reader_pen_$theme.png'),
      );
      await reader.close();
    }, variant: onWindows);
  }
}

class FakeRecogniser implements HandwritingRecogniser {
  FakeRecogniser(this.words);

  String? words;
  List<Float64List>? sent;

  @override
  Future<List<String>> languages() async => ['English'];

  @override
  Future<String?> read(List<Float64List> strokes) async {
    sent = strokes;
    return words;
  }
}
