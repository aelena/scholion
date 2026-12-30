import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/annotation_repository.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/book_repository.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/zettel_repository.dart';
import 'package:scholion/design/theme.dart';
import 'package:scholion/features/annotations/annotations_controller.dart';
import 'package:scholion/features/reading/book_server.dart';
import 'package:scholion/features/reading/reading_session.dart';
import 'package:scholion/features/zettels/notes_controller.dart';
import 'package:scholion/ui/reader/ebook/book_page.dart';
import 'package:scholion/ui/reader/reader_screen.dart';

import '../test/reader/kindle_books.dart';
import '../test/reader/sample_epub.dart';

/// E-books in the web view of the system, which no widget test has.
/// `flutter test integration_test/ebook_test.dart -d windows`, or a tablet.
///
/// With `--dart-define=SHOTS=<folder>` it leaves pictures of the screen there.
void main() {
  // Frames as in the real app, not only when the test pumps.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('scholion'));
  tearDown(() {
    try {
      folder.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows can hold on to a file for a moment. It is a temporary folder.
    }
  });

  const phrase = SampleEpub.phrase;

  for (final (format, plain, hostile) in [
    (BookFormat.epub, SampleEpub.build(), SampleEpub.build(trap: trapAddress)),
    (BookFormat.azw3, sampleAzw3, hostileAzw3),
    (BookFormat.mobi, sampleMobi, hostileMobi),
  ]) {
    testWidgets('a highlight stays on its words, ${format.name}', (
      tester,
    ) async {
      final app = _App(tester, folder, format);
      await app.open(plain);
      await app.shot('${format.name}_opened');
      await app.press('contents');
      await app.press('+');
      await app.press(SampleEpub.section);
      await app.press('contents');
      await app.until('the words', () => app.select(phrase));
      await app.until('the menu', () async => _dot.evaluate().isNotEmpty);
      await tester.tap(_dot);
      await app.untilPainted([phrase]);
      final mark = app.annotations.all.single;
      expect(mark.text, phrase);

      for (var i = 0; i < 4; i++) {
        await app.press('larger');
      }
      await app.untilPainted([phrase]);
      await app.shot('${format.name}_larger');
      await app.press('text');
      await app.press('garamond');
      await app.press('by scrolling');
      await app.press('open');
      await app.untilPainted([phrase]);
      await app.shot('${format.name}_scrolling');
      await app.press('text');

      // The next time, and with an address that no longer leads anywhere.
      final anchor = mark.anchor! as EpubAnchor;
      final [moved, gone] = app.annotations.highlight([
        (
          text: phrase,
          anchor: EpubAnchor(
            cfi: 'epubcfi(/6/4!/4/2,/1:0,/1:3)',
            prefix: anchor.prefix,
            suffix: anchor.suffix,
          ),
        ),
        (
          text: 'Words that this book never had',
          anchor: const EpubAnchor(cfi: 'epubcfi(/6/98!/4/2,/1:0,/1:3)'),
        ),
      ], HighlightColor.rose);
      await app.close();
      await app.open(plain, annotationId: moved.id);
      await app.untilPainted([phrase, phrase]);
      await app.press('notes');
      await app.untilShown('rose, unplaced');
      expect(find.textContaining(RegExp(r'^rose, p\. \d+$')), findsOneWidget);
      // What is stored stays as it was, for the day the words come back.
      expect(
        app.annotations.byId(gone.id)!.anchorJson,
        contains('epubcfi(/6/98!'),
      );
      await app.close();
    });

    testWidgets('a hostile book does nothing, ${format.name}', (tester) async {
      final asked = await _Trap.set();
      final app = _App(tester, folder, format);
      await app.open(hostile);
      await app.press('contents');
      await app.press('Of Gardens');
      await app.until(
        'the chapter',
        () async => (await app.ask(_chapterText)).startsWith('Of Gardens'),
      );
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(asked, isEmpty);
      expect(await app.ask('window.bookScriptRan'), '');
      expect(await app.ask(_chapterText), startsWith('Of Gardens'));
      await app.close();
    });
  }

  // SmartScreen is off in the web view, which is safe only as long as this holds.
  for (final (name, way) in [
    ('chapter', '_frame().defaultView.location.href = url'),
    ('window', 'window.open(url)'),
    ('page', 'window.location.href = url'),
  ]) {
    testWidgets('no web page opens inside the app, by the $name', (
      tester,
    ) async {
      final asked = await _Trap.set();
      final app = _App(tester, folder, BookFormat.epub);
      await app.open(SampleEpub.build());
      final settings = await app.page.web?.getSettings();
      expect(settings?.reputationCheckingRequired, isFalse);
      final url = jsonEncode('${trapAddress.resolve('/$name')}');
      final tried = await app.page.web?.evaluateJavascript(
        source:
            "(() => { const _frame = () => document.querySelector('foliate-view')"
            '.renderer.getContents()[0].doc; const url = $url; $way; '
            "return 'tried' })()",
      );
      expect(tried, 'tried');
      // The reader may give the book up after this. Nothing may be asked for.
      await Future<void>.delayed(const Duration(seconds: 3));
      await tester.pump();
      debugPrint(
        'After the $name, the book is '
        '${find.byType(InAppWebView).evaluate().isEmpty ? 'closed' : 'open'}',
      );
      expect(asked, isEmpty);
      await app.close();
    }, skip: !Platform.isWindows);
  }

  // Or the silence above would prove nothing.
  testWidgets('the same book without protection does a lot', (tester) async {
    final asked = await _Trap.set();
    final server = await BookServer.start(
      File('${folder.path}/book.epub')
        ..writeAsBytesSync(SampleEpub.build(trap: trapAddress)),
      load: rootBundle.load,
      policy: null,
    );
    addTearDown(server.close);
    final page = WebBookPage();
    final app = _App(tester, folder, BookFormat.epub)..page = page;
    var isOpen = false;
    await tester.pumpWidget(
      MaterialApp(
        home: page.build(server.page, (type, _) {
          if (type == 'ready') {
            page.call('open', [
              {
                'start': null,
                'marks': <Object>[],
                'look': _look,
                'isRaw': true,
              },
            ]);
          }
          if (type == 'opened') isOpen = true;
        }, () => fail('The page did not load')),
      ),
    );
    await app.until('open', () async => isOpen);
    page.call('goTo', [3]);
    await app.until('the trap', () async => asked.length > 3);
    await app.until(
      'a script',
      () async => (await app.ask('window.bookScriptRan')).contains('inline'),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the mouse and the keyboard of Windows', (tester) async {
    final app = _App(tester, folder, BookFormat.epub);
    await app.open(SampleEpub.build());
    await app.press('contents');
    await app.press('+');
    await app.press(SampleEpub.section);
    await app.press('contents');
    await app.until('the words', () => app.select(phrase));
    final box = await app.boxOfSelection();
    await app.ask(
      'reader.clearTarget() ?? _frame().getSelection().removeAllRanges()',
    );
    await tester.pump(const Duration(milliseconds: 500));

    // Select with the mouse.
    final mouse = await app.mouse;
    await mouse.moveTo(box.centerLeft + const Offset(1, 0));
    await mouse.down(box.centerLeft + const Offset(1, 0));
    for (var step = 1; step <= 10; step++) {
      await mouse.moveTo(
        Offset.lerp(
          box.centerLeft + const Offset(1, 0),
          box.centerRight - const Offset(1, 0),
          step / 10,
        )!,
      );
      await tester.pump(const Duration(milliseconds: 30));
    }
    await mouse.up();
    await app.until('the menu', () async => _dot.evaluate().isNotEmpty);
    await app.shot('mouse_selection');
    await tester.tap(_dot);
    await app.untilPainted([phrase]);

    // The page has the keyboard now, and gives it back for the search field.
    final above = box.topLeft - const Offset(0, 150);
    await mouse.moveTo(above);
    await mouse.down(above);
    await mouse.up();
    await tester.pump(const Duration(seconds: 1));
    debugPrint(
      'Page has the keyboard: ${await app.ask('document.hasFocus()')}',
    );
    await app.typeInWindows('^f');
    await app.until(
      'the search field',
      () async => find.byType(TextField).evaluate().isNotEmpty,
    );
    await app.typeInWindows('confute');
    await app.until(
      'the typed word',
      () async =>
          tester.widget<TextField>(find.byType(TextField)).controller!.text ==
          'confute',
    );
    await app.untilShown('1 / 1');
    await app.close();
  }, skip: !Platform.isWindows);
}

final _dot = find.bySemanticsLabel(RegExp(r'(to|in) ochre$'));

const _chapterText =
    "document.querySelector('foliate-view').renderer"
    '.getContents()[0]?.doc?.body?.innerText.trim()';

const _look = {
  'isDark': false,
  'paper': '#fff',
  'ink': '#000',
  'line': '#888',
  'accent': '#833',
  'selection': '#ccc',
  'found': '#cc8',
  'foundCurrent': '#c88',
  'washes': {'ochre': '#ec8', 'sage': '#ec8', 'slate': '#ec8', 'rose': '#ec8'},
  'size': 19,
  'font': 'book',
  'lines': 1.5,
  'forcesLines': false,
  'width': 600,
  'flow': 'pages',
  'margin': 76,
};

/// Everything that asks for something outside the book ends up here.
abstract final class _Trap {
  static Future<Set<String>> set() async {
    final asked = <String>{};
    final server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      trapAddress.port,
    );
    server.listen((request) {
      asked.add(request.uri.path);
      request.response.headers.set('Access-Control-Allow-Origin', '*');
      unawaited(request.response.close());
    });
    addTearDown(() => server.close(force: true));
    return asked;
  }
}

/// The real reader on one book. What is marked lasts as long as the test.
class _App {
  _App(this.tester, this.folder, this.format);

  final WidgetTester tester;
  final Directory folder;
  final BookFormat format;
  late WebBookPage page;
  LibraryDatabase? _database;
  late AnnotationsController annotations;

  Future<void> open(Uint8List bytes, {String? annotationId}) async {
    final book = Book(
      id: 'bk_1',
      title: 'The Essays',
      authors: const ['Francis Bacon'],
      year: 1625,
      format: format,
    );
    var database = _database;
    if (database == null) {
      database = _database = await LibraryDatabase.open(null);
      addTearDown(database.close);
      BookRepository(database).add(book, sha256: 'x', localPath: 'x');
    }
    final notes = NotesController(ZettelRepository(database));
    annotations = AnnotationsController(
      AnnotationRepository(database),
      book.id,
      onCited: notes.refresh,
    );
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: appTheme(Brightness.light),
        home: ReaderScreen(
          key: UniqueKey(),
          session: ReadingSession(
            book: book,
            file: File('${folder.path}/book.${format.name}')
              ..writeAsBytesSync(bytes),
            annotations: annotations,
            notes: notes,
            annotationId: annotationId,
            start: null,
            onMoved: (_) {},
          ),
          openPage: () => page = WebBookPage(),
          onOpenAddress: (address) => fail('It opened $address'),
          onOpenNote: (_) async => null,
        ),
      ),
    );
    await until('the first page', () async => _place.evaluate().isNotEmpty);
  }

  static int _missing = 0;

  static final _place = find.textContaining(RegExp(r'^\d+ / \d+$'));

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 500));
  }

  /// Waits for something that takes as long as it takes.
  Future<void> until(String what, Future<bool> Function() isTrue) async {
    final watch = Stopwatch()..start();
    while (!await isTrue()) {
      if (watch.elapsed > const Duration(seconds: 40)) {
        await shot('missing_${_missing++}');
        debugPrint('Painted: ${await ask('reader.painted()')}');
        fail('Never: $what');
      }
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> untilShown(String text) =>
      until('"$text"', () async => find.text(text).evaluate().isNotEmpty);

  TestGesture? _mouse;
  bool _isLeft = false;

  Future<TestGesture> get mouse async {
    if (_mouse case final mouse?) return mouse;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(300, 300));
    addTearDown(mouse.removePointer);
    return _mouse = mouse;
  }

  /// Brings the words back, which fade after a rest.
  Future<void> wake() async {
    await (await mouse).moveTo(Offset(_isLeft ? 300 : 310, 300));
    _isLeft = !_isLeft;
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> press(String word) async {
    await untilShown(word);
    await wake();
    await tester.tap(find.text(word).first);
    await tester.pump(const Duration(milliseconds: 500));
  }

  /// What [script] is in the page, as text.
  Future<String> ask(String script) async {
    final answer = await page.web?.evaluateJavascript(
      source:
          "(() => { const _frame = () => document.querySelector('foliate-view')"
          '.renderer.getContents()[0].doc; '
          "try { return JSON.stringify([$script]) } catch (e) { return '[null]' } })()",
    );
    if (answer is! String) return '';
    final value = (jsonDecode(answer) as List).single;
    return value is String ? value : (value == null ? '' : jsonEncode(value));
  }

  /// Selects [words] in the chapter on the screen, and turns to them.
  Future<bool> select(String words) async =>
      await ask('''
(() => {
  const doc = _frame()
  const walker = doc.createTreeWalker(doc.body, NodeFilter.SHOW_TEXT)
  while (walker.nextNode()) {
    const at = walker.currentNode.data.indexOf(${jsonEncode(words)})
    if (at < 0) continue
    const range = doc.createRange()
    range.setStart(walker.currentNode, at)
    range.setEnd(walker.currentNode, at + ${words.length})
    const frame = doc.defaultView.frameElement
    const x = range.getBoundingClientRect().left
      + frame.getBoundingClientRect().left
    const seen = frame.parentElement.parentElement.getBoundingClientRect()
    // The heading can be the last line of its page, and the next page starts
    // inside the window, out of sight.
    if (x >= seen.right) return reader.turn('next'), false
    if (x < seen.left) return false
    doc.getSelection().setBaseAndExtent(
      walker.currentNode, at, walker.currentNode, at + ${words.length})
    return true
  }
  return false
})()''') ==
      'true';

  Future<Rect> boxOfSelection() async {
    final box = jsonDecode(
      await ask('''
(() => {
  const doc = _frame()
  const box = doc.getSelection().getRangeAt(0).getBoundingClientRect()
  const frame = doc.defaultView.frameElement.getBoundingClientRect()
  return [box.left + frame.left, box.top + frame.top, box.width, box.height]
})()'''),
    ) as List;
    final [left, top, width, height] = box.cast<num>();
    return Rect.fromLTWH(
      left.toDouble(),
      top.toDouble(),
      width.toDouble(),
      height.toDouble(),
    );
  }

  /// Waits until exactly the highlights on [texts] are painted over their
  /// words, less than two pixels off.
  Future<void> untilPainted(List<String> texts) =>
      until('highlights on $texts', () async {
        final painted = jsonDecode(switch (await ask('reader.painted()')) {
          '' => '[]',
          final list => list,
        });
        return painted is List &&
            painted.length == texts.length &&
            painted.indexed.every(
              (it) =>
                  it.$2 is Map &&
                  (it.$2 as Map)['text'] == texts[it.$1] &&
                  ((it.$2 as Map)['off'] as num? ?? 99) < 2,
            );
      });

  static const _shots = String.fromEnvironment('SHOTS');

  Future<void> shot(String name) async {
    if (_shots.isEmpty || !Platform.isWindows) return;
    await tester.pump(const Duration(seconds: 1));
    await _powershell(
      'Add-Type -AssemblyName System.Windows.Forms,System.Drawing; '
      r'$b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds; '
      r'$i = New-Object System.Drawing.Bitmap $b.Width, $b.Height; '
      r'[System.Drawing.Graphics]::FromImage($i).CopyFromScreen(0, 0, 0, 0, $i.Size); '
      "\$i.Save('$_shots/$name.png')",
    );
  }

  /// Presses keys as a person would, not through Flutter.
  Future<void> typeInWindows(String keys) => _powershell(
    'Add-Type -AssemblyName System.Windows.Forms; '
    "[System.Windows.Forms.SendKeys]::SendWait('$keys'); "
    'Add-Type -Namespace W -Name U -MemberDefinition '
    '\'[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();\'; '
    r'$h = [W.U]::GetForegroundWindow(); '
    r'Write-Output "In front: $((Get-Process | Where-Object MainWindowHandle -eq $h).ProcessName)"',
  );

  static Future<void> _powershell(String command) async {
    final result = await Process.run('powershell', [
      '-NoProfile',
      '-Command',
      command,
    ]);
    if (result.exitCode != 0) debugPrint('${result.stderr}');
    if ('${result.stdout}'.isNotEmpty) debugPrint('${result.stdout}');
  }
}
