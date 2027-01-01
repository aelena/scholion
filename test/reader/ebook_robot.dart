import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/annotation_repository.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/book_repository.dart';
import 'package:scholion/data/book_text.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/reading_position.dart';
import 'package:scholion/data/zettel_repository.dart';
import 'package:scholion/design/theme.dart';
import 'package:scholion/features/annotations/annotations_controller.dart';
import 'package:scholion/features/reading/reading_session.dart';
import 'package:scholion/features/zettels/notes_controller.dart';
import 'package:scholion/ui/reader/ebook/book_page.dart';
import 'package:scholion/ui/reader/reader_screen.dart';

/// Stands in for the web view: it keeps what it is asked, and says what the
/// test tells it to. What the real page does is tested in integration_test/.
class FakePage implements BookPage {
  FakePage([this.picture]);

  /// What the real page looked like, for the pictures of the whole screen.
  final ImageProvider? picture;

  final calls = <(String, List<Object?>)>[];
  int keyboardReleases = 0;
  late PageMessage say;
  late VoidCallback fail;

  Iterable<List<Object?>> callsOf(String function) =>
      calls.where((call) => call.$1 == function).map((call) => call.$2);

  @override
  Widget build(Uri address, PageMessage onMessage, VoidCallback onFailed) {
    say = onMessage;
    fail = onFailed;
    return switch (picture) {
      final picture? => Image(image: picture, fit: BoxFit.fill),
      null => const SizedBox.expand(key: ValueKey('page')),
    };
  }

  @override
  void call(String function, [List<Object?> arguments = const []]) =>
      calls.add((function, arguments));

  @override
  void releaseKeyboard() => keyboardReleases++;
}

/// The reader on an e-book whose page is a [FakePage].
class EbookRobot {
  EbookRobot(this.tester, {ImageProvider? picture}) : page = FakePage(picture);

  final WidgetTester tester;
  final FakePage page;
  final kept = <ReadingPosition>[];
  final keptText = <BookText>[];
  final opened = <Uri>[];
  late AnnotationsController annotations;

  static const phraseCfi = 'epubcfi(/6/6!/4/56,/1:0,/1:34)';
  static const box = {'left': 340, 'top': 400, 'right': 600, 'bottom': 425};

  static const _book = Book(
    id: 'bk_1',
    title: 'The Essays',
    authors: ['Francis Bacon'],
    year: 1625,
    format: BookFormat.epub,
  );

  Future<void> open({
    ReadingPosition? start,
    BookText text = const BookText(),
    Size size = const Size(1360, 900),
    Brightness brightness = Brightness.light,
    double pixelRatio = 1,
    bool waits = true,
    String? markedCfi,
    String? words,
  }) async {
    tester.view
      ..devicePixelRatio = pixelRatio
      ..physicalSize = size * pixelRatio;
    addTearDown(tester.view.reset);
    final database = (await tester.runAsync(() => LibraryDatabase.open(null)))!;
    addTearDown(database.close);
    BookRepository(database).add(_book, sha256: 'x', localPath: 'x');
    final notes = NotesController(ZettelRepository(database));
    annotations = AnnotationsController(
      AnnotationRepository(database),
      _book.id,
      onCited: notes.refresh,
    );
    final marked = markedCfi == null
        ? null
        : annotations.highlight([
            (text: 'Studies', anchor: EpubAnchor(cfi: markedCfi)),
          ], HighlightColor.ochre).single;
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme(brightness),
          home: ReaderScreen(
            session: ReadingSession(
              book: _book,
              file: File('unused'),
              annotations: annotations,
              notes: notes,
              annotationId: marked?.id,
              words: words,
              start: start,
              text: text,
              onText: keptText.add,
              onMoved: kept.add,
            ),
            openPage: () => page,
            onOpenAddress: opened.add,
            onOpenNote: (_) async => null,
          ),
        ),
      );
      // The server starts outside the test's clock.
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (page.picture case final picture?) {
        await precacheImage(picture, tester.element(find.byType(ReaderScreen)));
      }
    });
    await tester.pump();
    if (!waits) return;
    page
      ..say('ready', {})
      ..say('opened', {'isFixed': false});
    move(page: 5, cfi: 'epubcfi(/6/6!/4/2)', offset: 0.23, entry: 1);
    page.say('contents', {
      'entries': [
        {'id': 0, 'title': 'Of Truth', 'href': 'c1.xhtml', 'page': 1},
        {
          'id': 1,
          'title': ' Of\n Studies ',
          'href': 'c2.xhtml',
          'page': 5,
          'children': [
            {
              'id': 2,
              'title': 'Of Expert Men',
              'href': 'c2.xhtml#expert',
              'page': 8,
            },
          ],
        },
        {'id': 3, 'title': 'Of Gardens', 'href': 'c3.xhtml', 'page': 13},
        {'id': 4, 'title': 'Of Friendship', 'href': 'c4.xhtml', 'page': 17},
      ],
    });
    await rest();
  }

  void move({
    required int page,
    required String cfi,
    required double offset,
    int? entry,
  }) => this.page.say('moved', {
    'page': page,
    'pageCount': 20,
    'cfi': cfi,
    'offset': offset,
    'extent': 0.05,
    'entry': entry,
    'target': null,
  });

  Future<void> select({Map<String, Object?> box = EbookRobot.box}) async {
    page.say('selected', {
      'text': 'Read not to contradict and confute',
      'box': box,
      'cfi': phraseCfi,
      'prefix': 'Of Expert Men',
      'suffix': '; nor to believe',
    });
    await rest();
  }

  Future<void> rest() async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> press(String word) async {
    await tester.tap(find.text(word).first);
    await rest();
  }

  Future<void> key(
    String key, {
    bool control = false,
    bool shift = false,
  }) async {
    page.say('key', {'key': key, 'control': control, 'shift': shift});
    await rest();
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 40));
  }

  static void setClipboard(WidgetTester tester, void Function(String) onCopy) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          onCopy((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
  }
}
