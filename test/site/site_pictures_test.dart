import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/book_files.dart';
import 'package:scholion/data/ink.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/reading_position.dart';
import 'package:scholion/design/theme.dart';
import 'package:scholion/features/library/library_controller.dart';
import 'package:scholion/ui/library/library_home.dart';

import '../reader/reader_harness.dart';
import '../reader/sample_pdf.dart';
import '../ui/library_harness.dart' show onAndroid, onWindows, phone;
import 'site_sample.dart';

/// The pictures of the website, drawn by the app itself, so that a change to a
/// screen cannot leave an old picture on the site. Compared on Linux only. After
/// a deliberate change:
/// `flutter test --update-goldens test/site/site_pictures_test.dart`
void main() {
  const wide = Size(1200, 780);
  const start = PdfPosition(pageIndex: 6, y: 0.57);

  late Directory folder;
  late File book;
  setUpAll(() async {
    folder = Directory.systemTemp.createTempSync('scholion');
    final pdf = await SamplePdf.build(text: ofStudies, hasSection: false);
    book = File('${folder.path}/book.pdf')..writeAsBytesSync(pdf.bytes);
  });
  tearDownAll(() => folder.deleteSync(recursive: true));

  Future<void> matches(String name) => expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('../../site/pictures/$name.png'),
  );

  Future<void> showLibraryHome(
    WidgetTester tester,
    Size size,
    Brightness brightness,
  ) async {
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = size * 2;
    addTearDown(tester.view.reset);
    final database = (await tester.runAsync(() => LibraryDatabase.open(null)))!;
    fillSiteLibrary(database);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: appTheme(brightness),
        home: LibraryHome(
          open: () async => LibraryController(database, BookFiles(folder)),
          links: () => const Stream.empty(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, String word) async {
    await tester.tap(find.text(word).first);
    await tester.pumpAndSettle();
  }

  Future<void> mark(ReaderRobot reader) async {
    final weigh = await reader.passage(7, 'Read not', 'consider.');
    final sloth = await reader.passage(7, 'To spend too', 'sloth;');
    final plants = await reader.passage(7, 'natural abilities', 'by study;');
    final marks = reader.annotations;
    marks
      ..highlight([sloth], HighlightColor.rose)
      ..highlight([plants], HighlightColor.sage);
    final noted = marks.highlight([weigh], HighlightColor.ochre).single;
    marks.setNote(noted.id, 'Suspend the verdict, then look.');
    await reader.settle();
  }

  for (final brightness in Brightness.values) {
    final theme = brightness.name;

    testWidgets('library and graph, $theme', (tester) async {
      await showLibraryHome(tester, wide, brightness);
      await press(tester, 'The Essays');
      await matches('library_$theme');
      // Further down than the window reaches.
      await tester.ensureVisible(find.text('notes'));
      await tester.pumpAndSettle();
      await press(tester, 'notes');
      await press(tester, 'graph');
      await press(tester, 'attention');
      while (find.text('dismiss').evaluate().isNotEmpty) {
        await press(tester, 'dismiss');
      }
      await matches('theme_$theme');
    }, variant: onWindows);

    testWidgets('library on a phone, $theme', (tester) async {
      await showLibraryHome(tester, phone, brightness);
      await matches('phone_library_$theme');
    }, variant: onAndroid);

    testWidgets('reader, $theme', (tester) async {
      final reader = ReaderRobot(tester, book);
      await reader.open(
        start: start,
        size: wide,
        brightness: brightness,
        pixelRatio: 2,
      );
      await mark(reader);
      await reader.press('notes');
      await matches('reader_$theme');
      await reader.press('notes');

      final notes = reader.notes;
      final other = notes.add(title: 'Attention is a choice')!;
      final note = notes.addFrom(
        reader.annotations.all.last,
        title: 'Reading without a verdict',
      )!;
      notes.edit(
        note.id,
        body:
            'Bacon asks the reader to weigh before agreeing or objecting. A '
            'margin is the right place to practise it: a note there can be a '
            'question, and it does not have to win.\n\n'
            'See [[${other.id}|Attention is a choice]].',
      );
      await reader.press('notes');
      await reader.press('Reading without a verdict');
      await matches('note_$theme');
      await reader.close();
    }, variant: onWindows);

    testWidgets('pen, $theme', (tester) async {
      final reader = ReaderRobot(tester, book);
      await reader.open(
        start: start,
        size: wide,
        brightness: brightness,
        pixelRatio: 2,
        pen: const Pen(color: PenColor.slate),
      );
      await _write(reader);
      await reader.press('pen');
      await matches('pen_$theme');
      await reader.close();
    }, variant: onWindows);

    testWidgets('reader on a phone, $theme', (tester) async {
      final reader = ReaderRobot(tester, book);
      await reader.open(
        start: start,
        size: phone,
        brightness: brightness,
        pixelRatio: 2,
      );
      await mark(reader);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await reader.settle();
      await matches('phone_reader_$theme');
      await reader.close();
    }, variant: onAndroid);
  }
}

/// A line under some words, a brace beside a passage and a question mark.
Future<void> _write(ReaderRobot reader) async {
  var at = Duration.zero;
  void stroke(PenColor color, double width, List<Offset> through) {
    final path = Path()..moveTo(through.first.dx, through.first.dy);
    for (var i = 1; i < through.length - 1; i++) {
      final end = Offset.lerp(through[i], through[i + 1], 0.5)!;
      path.quadraticBezierTo(through[i].dx, through[i].dy, end.dx, end.dy);
    }
    path.lineTo(through.last.dx, through.last.dy);
    final line = path.computeMetrics().single;
    final steps = line.length ~/ 1.5;
    reader.annotations.addStroke(
      6,
      InkStroke(
        color: color.name,
        width: width,
        points: [
          for (var i = 0; i <= steps; i++)
            if (line.getTangentForOffset(line.length * i / steps)
                case final point?)
              (
                x: point.position.dx / SamplePdf.width,
                y: point.position.dy / SamplePdf.height,
                // A hand presses less where it starts and stops.
                pressure: 0.2 + 0.35 * math.sin(math.pi * i / steps),
                millis: i * 6,
              ),
        ],
      ),
      start: at,
      end: at += const Duration(milliseconds: 500),
    );
  }

  stroke(PenColor.slate, 0.005, const [
    Offset(115, 384),
    Offset(170, 382.5),
    Offset(230, 385),
    Offset(300, 383),
    Offset(362, 384),
  ]);
  stroke(PenColor.rose, 0.005, const [
    Offset(370, 288),
    Offset(378, 290),
    Offset(376, 304),
    Offset(376, 318),
    Offset(385, 324),
    Offset(376, 330),
    Offset(376, 344),
    Offset(378, 358),
    Offset(370, 361),
  ]);
  stroke(PenColor.rose, 0.005, const [
    Offset(392, 317),
    Offset(394, 310),
    Offset(402, 309),
    Offset(404, 317),
    Offset(397, 322),
    Offset(397, 329),
  ]);
  stroke(PenColor.rose, 0.006, const [
    Offset(397, 335),
    Offset(397.5, 336),
    Offset(397, 337),
  ]);
  await reader.settle();
}
