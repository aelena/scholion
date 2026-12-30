import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/annotation_repository.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/book_repository.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/note_shelves.dart';
import 'package:scholion/data/zettel.dart';
import 'package:scholion/data/zettel_repository.dart';
import 'package:scholion/features/zettels/notes_controller.dart';

void main() {
  late LibraryDatabase database;
  late ZettelRepository repository;
  late NotesController notes;

  setUp(() async {
    database = await LibraryDatabase.open(null);
    repository = ZettelRepository(database);
    notes = NotesController(repository);
    for (final (id, title) in [('bk_1', 'The Essays'), ('bk_2', 'Emma')]) {
      BookRepository(database).add(
        Book(
          id: id,
          title: title,
          authors: const ['Someone'],
          year: null,
          format: BookFormat.pdf,
        ),
        sha256: id,
        localPath: id,
      );
    }
  });
  tearDown(() => database.close());

  Citation quoteAt(String bookId, Anchor anchor) {
    final mark = Annotation.highlight(
      bookId: bookId,
      passage: (text: 'Words', anchor: anchor),
      color: HighlightColor.ochre,
      now: DateTime.now(),
    );
    AnnotationRepository(database).apply(saved: [mark]);
    return Citation.of(annotationId: mark.id, bookId: bookId);
  }

  Citation quote(String bookId, int page) =>
      quoteAt(bookId, PdfAnchor(pageIndex: page - 1, rects: const []));

  String add(String title, {String? continues, Citation? source}) {
    // Ids tell which is older only when some time lies between them.
    sleep(const Duration(milliseconds: 2));
    return repository
        .add(title: title, continues: continues, source: source)
        .id;
  }

  List<String> show(List<Shelf> shelves) => [
    for (final shelf in shelves)
      '${shelf.name}: ${[
        for (final (:note, :passage) in shelf.notes) [note.name, ?passage?.page].join(' '),
      ].join(', ')}',
  ];

  test('a theme begins with the notes it links to itself', () {
    final shared = quote('bk_1', 7);
    final theme = repository
        .add(title: 'Judgment', tags: const ['theme'], source: shared)
        .id;
    final busy = add('Busy');
    add('Cites the same', source: shared);
    final start = add('Start here');
    final other = add('Alone');
    repository
      ..link(busy, theme, LinkRelation.supports)
      ..link(busy, start, LinkRelation.related)
      ..link(theme, start, LinkRelation.related);
    expect(show(notes.shelves.themes), [
      'Judgment: Start here, Busy, Cites the same',
      'null: Alone',
    ]);
    expect(notes.shelves.themes.first.themeId, theme);
    repository.delete(other);
    notes.refresh();
    expect(notes.shelves.themes, hasLength(1));
  });

  test('a book has its notes in the order of its pages', () {
    final late = add('Late', source: quote('bk_1', 90));
    add('Early', source: quote('bk_1', 12));
    repository
      ..cite(late, quote('bk_1', 40))
      ..cite(late, quote('bk_2', 3));
    add('Alone');
    expect(show(notes.shelves.books), [
      'Emma: Late 3',
      'The Essays: Early 12, Late 40',
      'null: Alone',
    ]);
  });

  test('an e-book has its notes in the order of its words', () {
    Citation words(String cfi) => quoteAt('bk_2', EpubAnchor(cfi: cfi));
    final late = add('A late one', source: words('epubcfi(/6/20!/4/2,/1:0)'));
    add('Early', source: words('epubcfi(/6/4!/4/2,/1:0)'));
    repository.cite(late, words('epubcfi(/6/10!/4/2,/1:0)'));
    add('Between', source: words('epubcfi(/6/12!/4/2,/1:0)'));
    expect(show(notes.shelves.books), ['Emma: Early, A late one, Between']);
  });

  test('a project is on no shelf', () {
    final one = add('One');
    final project = repository
        .add(title: 'Thesis', tags: const [projectTag], books: const ['bk_1'])
        .id;
    repository
      ..link(one, project, LinkRelation.extending)
      ..link(project, one, LinkRelation.related);
    expect(show(notes.shelves.themes), ['null: One']);
    expect(show(notes.shelves.books), ['null: One']);
    expect(notes.shelves.sequences, isEmpty);
    expect(notes.shelves.around(project), (previous: null, next: null));
  });

  test('notes stand behind the one they continue', () {
    final one = add('One');
    final a = add('A', continues: one);
    add('B', continues: one);
    final a1 = add('A1', continues: a);
    add('A2', continues: a);
    final two = add('Two');
    add('Two A', continues: two);
    add('Alone');
    List<String> numbers() => [
      for (final (:note, :number, :depth) in notes.shelves.sequences)
        '$number $depth ${note.name}',
    ];
    expect(numbers(), [
      '1 0 One',
      '1a 1 A',
      '1a1 2 A1',
      '1a2 2 A2',
      '1b 1 B',
      '2 0 Two',
      '2a 1 Two A',
    ]);
    expect(notes.shelves.before(a1), {a, one});
    final around = notes.shelves.around(a);
    expect((around.previous?.name, around.next?.name), ('One', 'A1'));
    // One line of thought does not run into the next.
    expect(notes.shelves.around(two).previous, isNull);

    // Two devices can together make a circle, which has to have a start.
    repository.link(one, a1, LinkRelation.extending);
    notes.refresh();
    expect(notes.shelves.sequences, hasLength(7));

    // Only `extends` counts, and what is deleted leaves no gap.
    repository
      ..unlink(one, a1)
      ..relate(a, one, LinkRelation.related);
    notes.refresh();
    expect(numbers().take(3), ['1 0 One', '1a 1 B', '2 0 A']);
  });
}
