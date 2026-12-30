import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/annotation_repository.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/book_repository.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/zettel.dart';
import 'package:scholion/data/zettel_repository.dart';
import 'package:scholion/design/theme.dart';
import 'package:scholion/features/zettels/notes_controller.dart';
import 'package:scholion/ui/notes/notes_screen.dart';

/// The notes screen on a real library in memory.
class NotesRobot {
  NotesRobot(this.tester);

  final WidgetTester tester;
  late final LibraryDatabase database;
  late final ZettelRepository repository;
  late final NotesController notes;
  final openedPassages = <CitedPassage>[];
  final openedBooks = <String>[];
  final openedAddresses = <Uri>[];

  /// The notes of the approved screen.
  late final String verdict;
  late final String attention;
  late final String critic;

  Future<void> fill() async {
    database = (await tester.runAsync(() => LibraryDatabase.open(null)))!;
    addTearDown(database.close);
    // So that the dates in the pictures stay the same.
    repository = ZettelRepository(database);
    BookRepository(database).add(
      const Book(
        id: 'bk_1',
        title: 'The Essays',
        authors: ['Francis Bacon'],
        year: 1625,
        format: BookFormat.pdf,
      ),
      sha256: 'x',
      localPath: 'x',
    );
    final mark = Annotation.highlight(
      bookId: 'bk_1',
      passage: (
        text:
            'Read not to contradict and confute; nor to believe and take for '
            'granted; nor to find talk and discourse; but to weigh and '
            'consider.',
        anchor: const PdfAnchor(pageIndex: 203, rects: []),
      ),
      color: HighlightColor.ochre,
      now: DateTime.utc(2026, 12, 27),
    );
    AnnotationRepository(database).apply(saved: [mark]);
    String add(String title, String body) =>
        repository.add(title: title, body: body).id;
    critic = add(
      'A critic must take sides',
      'To weigh for ever is also a verdict.',
    );
    final marginalia = add(
      'Marginalia as conversation',
      'The margin answers back.',
    );
    attention = add(
      'Attention is a choice',
      'What I attend to is what I will have lived.',
    );
    verdict = repository
        .add(
          title: 'Reading without a verdict',
          body:
              'Bacon asks the reader to weigh before agreeing or objecting. '
              'Husserl later makes a discipline of the same gesture: set the '
              'judgment aside, and what remains is the thing itself.\n\n'
              'A margin is the right place to practise it. A note there can be '
              'a question, and it does not have to win. See '
              '[[$attention|Attention is a choice]].',
          source: Citation.of(annotationId: mark.id, bookId: 'bk_1'),
        )
        .id;
    repository
      ..relate(verdict, attention, LinkRelation.extending)
      ..edit(
        critic,
        body:
            'To weigh for ever is also a verdict. '
            'Against [[$verdict|Reading without a verdict]].',
      )
      ..relate(critic, verdict, LinkRelation.contradicts)
      ..edit(
        marginalia,
        body: 'The margin answers back: [[$verdict|Reading without a verdict]]',
      )
      ..relate(marginalia, verdict, LinkRelation.supports);
    database.db.execute(
      "UPDATE zettels SET updated_hlc = '2026-12-27T12:00:00.00' || "
      "(CASE id WHEN ? THEN 3 WHEN ? THEN 2 WHEN ? THEN 1 ELSE 0 END) || "
      "'Z-0000-devA'",
      [verdict, attention, marginalia],
    );
    notes = NotesController(repository);
  }

  /// Adds so many notes that no list shows them all: under a theme, and each
  /// behind the one before.
  void crowd() {
    final theme = notes.addTheme('Practice')!.id;
    final ids = [theme];
    String? last;
    for (var i = 1; i <= 60; i++) {
      final title = 'Exercise $i';
      last = last == null
          ? notes.add(title: title)!.id
          : notes.continueWith(last, title: title);
      notes.link(theme, last!, LinkRelation.related);
      ids.add(last);
    }
    // The pictures show the day, which must not be today's.
    for (final (index, id) in ids.indexed) {
      final part = '$index'.padLeft(3, '0');
      database.db.execute('UPDATE zettels SET updated_hlc = ? WHERE id = ?', [
        '2026-12-27T13:00:00.${part}Z-0000-devA',
        id,
      ]);
    }
    notes.refresh();
  }

  /// Adds a theme and a line of thought to the notes of [fill].
  void shelve() {
    final theme = notes.addTheme('Judgment')!.id;
    for (final id in [verdict, critic, attention]) {
      notes.link(id, theme, LinkRelation.supports);
    }
    String continued(String id, String title) {
      // Ids tell which is older only when some time lies between them.
      sleep(const Duration(milliseconds: 2));
      return notes.continueWith(id, title: title)!;
    }

    final second = continued(attention, 'What I let pass');
    continued(attention, 'Choosing takes practice');
    continued(second, 'Silence is also an answer');
  }

  Future<void> show({
    Size size = const Size(1360, 900),
    Brightness brightness = Brightness.light,
    double pixelRatio = 1,
    double textScale = 1,
    String? openId,
    String query = '',
  }) async {
    tester.view
      ..devicePixelRatio = pixelRatio
      ..physicalSize = size * pixelRatio;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: appTheme(brightness),
        home: NotesScreen(
          notes: notes,
          openId: openId,
          query: query,
          onOpenPassage: (passage, _) async {
            openedPassages.add(passage);
            return true;
          },
          onOpenAddress: openedAddresses.add,
          bookWith: (id) =>
              BookRepository(database)
                  .all()
                  .where((book) => book.id == id)
                  .firstOrNull,
          onOpenBook: (book, _) async {
            openedBooks.add(book.id);
            return true;
          },
          onExport: () async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> press(String word) async {
    await tester.tap(find.text(word).first);
    await tester.pumpAndSettle();
  }

  Finder get title => find.byType(TextField).first;
  Finder get body => find.byType(TextField).last;

  /// Lets the pause pass after which writing is kept.
  Future<void> pause() async {
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }
}
