import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/annotation_repository.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/book_files.dart';
import 'package:scholion/data/book_repository.dart';
import 'package:scholion/data/hlc.dart';
import 'package:scholion/data/ink.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/zettel.dart';
import 'package:scholion/data/zettel_repository.dart';

Book _book(String id, String title, {List<String> authors = const []}) => Book(
  id: id,
  title: title,
  authors: authors,
  year: 1625,
  format: BookFormat.pdf,
  pageCount: 9,
);

void main() {
  late LibraryDatabase database;
  late BookRepository books;

  setUp(() async {
    database = await LibraryDatabase.open(null);
    books = BookRepository(database);
  });
  tearDown(() => database.close());

  void add(Book book) =>
      books.add(book, sha256: 'hash of ${book.id}', localPath: 'at/${book.id}');
  List<Object?> column(String sql) => [
    for (final row in database.db.select(sql)) row.columnAt(0),
  ];

  test('a book ID comes from the file hash, as in the spec', () {
    expect(
      bookIdOf(
        '9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08',
      ),
      'bk_t6dnbamijr6wlgrp5kqmkwwqcw',
    );
  });

  test('adding writes the row, the search index and the outbox', () {
    add(_book('bk_1', 'The Essays', authors: ['Francis Bacon']));
    final book = books.all().single;
    expect((book.title, book.authors.single), ('The Essays', 'Francis Bacon'));
    expect((book.year, book.pageCount, book.isOnDevice), (1625, 9, true));
    expect(books.search('bacon'), {'bk_1'});
    expect(column('SELECT logical_path FROM sync_outbox ORDER BY seq'), [
      'at/bk_1',
      'books/bk_1/meta.json',
    ]);
  });

  test('a failed write leaves nothing behind', () {
    add(_book('bk_1', 'One'));
    expect(() => add(_book('bk_1', 'Again')), throwsException);
    database.db.execute(
      'CREATE TRIGGER refuse BEFORE INSERT ON sync_outbox '
      "BEGIN SELECT RAISE(ABORT, 'full'); END",
    );
    expect(() => add(_book('bk_2', 'Two')), throwsException);
    expect(books.all().single.title, 'One');
    expect(books.search('two'), isEmpty);
  });

  test('saving replaces the search entry and queues one upload', () {
    add(_book('bk_1', 'Old'));
    final before = column('SELECT updated_hlc FROM books').single! as String;
    for (final title in ['Newer', 'Newest']) {
      books.saveDetails(
        books
            .byId('bk_1')!
            .withDetails(
              title: title,
              authors: ['A'],
              year: null,
              series: 'S',
              tags: ['pkm'],
              topics: ['method'],
            ),
      );
    }
    final book = books.byId('bk_1')!;
    expect((book.title, book.year, book.series), ('Newest', null, 'S'));
    expect(book.tags, ['pkm']);
    expect(book.topics, ['method']);
    expect(book.pageCount, 9);
    expect(books.search('old'), isEmpty);
    expect(books.search('newest pkm'), {'bk_1'});
    expect(
      column(
        "SELECT count(*) FROM sync_outbox WHERE logical_path LIKE '%meta%'",
      ),
      [1],
    );
    final after = column('SELECT updated_hlc FROM books').single! as String;
    expect(after.compareTo(before), greaterThan(0));
  });

  test('search ignores accents, matches word starts and reads no syntax', () {
    add(_book('bk_1', 'Oráculo manual', authors: ['Baltasar Gracián']));
    add(_book('bk_2', 'C++ "in" depth'));
    expect(books.search('oraculo gracian'), {'bk_1'});
    expect(books.search('orac'), {'bk_1'});
    expect(books.search('orac depth'), isEmpty);
    expect(books.search('c++ "in"'), {'bk_2'});
    for (final odd in [
      'AND',
      'title:x',
      'a* OR',
      '(',
      '-x',
      "'",
      'NEAR(a b)',
    ]) {
      books.search(odd);
    }
    expect(books.search('  … '), isNull);
  });

  test('search finds a book by its highlights and notes', () {
    add(_book('bk_1', 'Ethica'));
    database.index(
      entityType: 'annotation',
      entityId: 'ann_1',
      bookId: 'bk_1',
      title: '',
      body: 'Deus sive Natura',
    );
    expect(books.search('natura'), {'bk_1'});
  });

  test('a reopened library keeps its books, device and clock', () async {
    final folder = Directory.systemTemp.createTempSync('scholion');
    addTearDown(() => folder.deleteSync(recursive: true));
    final path = '${folder.path}/library.db';
    final first = await LibraryDatabase.open(path);
    final stamp = first.write((hlc) => hlc);
    first.close();
    final second = await LibraryDatabase.open(path);
    final next = second.write((hlc) => hlc);
    expect(next.compareTo(stamp), greaterThan(0));
    expect(Hlc.parse(next).deviceId, Hlc.parse(stamp).deviceId);

    second.db.userVersion = 99;
    second.close();
    await expectLater(LibraryDatabase.open(path), throwsA(isA<NewerLibrary>()));
  });

  test('the clock never goes back and sorts as text', () {
    final late = DateTime.utc(2026, 12, 27, 8, 54);
    var clock = const Hlc(0, 0, 'devA').next(late);
    expect('$clock', '2026-12-27T08:54:00.000Z-0000-devA');
    expect('${Hlc.parse('$clock')}', '$clock');
    for (final now in [late, late.subtract(const Duration(hours: 1))]) {
      final next = clock.next(now);
      expect('$next'.compareTo('$clock'), greaterThan(0));
      clock = next;
    }
    final full = Hlc(late.millisecondsSinceEpoch, 0xffff, 'devA');
    expect('${full.next(late)}'.compareTo('$full'), greaterThan(0));
  });

  test('deleting takes everything along and leaves tombstones', () {
    books
      ..add(_book('bk_1', 'One'), sha256: 'a', localPath: 'books/bk_1/file.pdf')
      ..add(
        _book('bk_2', 'Two'),
        sha256: 'b',
        localPath: 'books/bk_2/file.pdf',
      );
    final marks = AnnotationRepository(database);
    final now = DateTime.now();
    final highlight = Annotation.highlight(
      bookId: 'bk_1',
      passage: (
        text: 'tasted',
        anchor: const PdfAnchor(pageIndex: 0, rects: []),
      ),
      color: HighlightColor.rose,
      now: now,
    );
    final ink = Annotation.ink(
      bookId: 'bk_1',
      pageIndex: 0,
      strokes: const [
        InkStroke(points: [(x: 0.5, y: 0.5, pressure: 0.3, millis: 0)]),
      ],
      now: now,
    );
    marks.apply(saved: [highlight, ink]);
    final book = books.byId('bk_1')!;
    expect((book.highlightCount, book.inkCount, book.markCount), (1, 1, 2));

    books.delete('bk_1');
    expect(books.all().single.title, 'Two');
    expect(books.search('tasted'), isEmpty);
    expect(books.search('one'), isEmpty);
    for (final table in ['annotations', 'ink']) {
      expect(column('SELECT * FROM $table'), isEmpty);
    }
    expect(column('SELECT id FROM tombstones').toSet(), {
      highlight.id,
      ink.id,
      'bk_1',
    });
    expect(
      [
        for (final row in database.db.select(
          "SELECT * FROM sync_outbox WHERE logical_path NOT LIKE '%bk_2%' "
          'ORDER BY seq',
        ))
          '${row['op_type']} ${row['logical_path']}',
      ],
      [
        'put tombstones/${database.deviceId}.json',
        'delete annotations/bk_1/${highlight.id}.json',
        'delete annotations/bk_1/${ink.id}.json',
        'delete ink/bk_1/${ink.id}.json.gz',
        'delete books/bk_1/file.pdf',
        'delete books/bk_1/meta.json',
      ],
    );

    // Its annotations stay deleted when it is added again.
    books.add(
      _book('bk_1', 'One'),
      sha256: 'a',
      localPath: 'books/bk_1/file.pdf',
    );
    expect(column('SELECT id FROM tombstones').toSet(), {highlight.id, ink.id});
    expect(
      column(
        "SELECT op_type FROM sync_outbox WHERE logical_path LIKE '%bk_1%'",
      ),
      ['delete', 'delete', 'delete', 'put', 'put'],
    );
  });

  test('deleting takes the citations out of linked notes, which stay', () {
    add(_book('bk_1', 'One'));
    add(_book('bk_2', 'Two'));
    Annotation highlight(String bookId) => Annotation.highlight(
      bookId: bookId,
      passage: (
        text: 'tasted',
        anchor: const PdfAnchor(pageIndex: 0, rects: []),
      ),
      color: HighlightColor.rose,
      now: DateTime.now(),
    );
    final (lost, kept) = (highlight('bk_1'), highlight('bk_2'));
    AnnotationRepository(database).apply(saved: [lost, kept]);
    final notes = ZettelRepository(database);
    Citation of(Annotation it) =>
        Citation.of(annotationId: it.id, bookId: it.bookId);
    final note = notes.add(title: 'Taste', body: 'Mine.', source: of(lost));
    notes.cite(note.id, of(kept));
    database.db.execute('DELETE FROM sync_outbox');
    books.delete('bk_1');
    final after = notes.byId(note.id)!;
    expect(after.body, 'Mine.');
    expect([for (final it in after.sources) it.annotationId], [kept.id]);
    expect(column('SELECT dst_id FROM edges'), [kept.id]);
    expect(
      column(
        "SELECT op_type FROM sync_outbox WHERE logical_path LIKE 'zettels/%'",
      ),
      ['put'],
    );
  });

  test('a deletion that fails changes nothing', () {
    add(_book('bk_1', 'One'));
    database.db.execute('DROP TABLE tombstones');
    expect(() => books.delete('bk_1'), throwsException);
    expect(books.search('one'), {'bk_1'});
    expect(books.all(), hasLength(1));
  });
}
