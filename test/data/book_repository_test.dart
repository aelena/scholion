import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/book_files.dart';
import 'package:scholion/data/book_repository.dart';
import 'package:scholion/data/hlc.dart';
import 'package:scholion/data/library_database.dart';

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
    database.db.execute('DROP TABLE sync_outbox');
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
    database.db
      ..execute(
        'INSERT INTO annotations (id, book_id, kind, anchor_json, created_at, '
        "updated_hlc) VALUES ('ann_1', 'bk_1', 'note', '{}', '', '')",
      )
      ..execute(
        'INSERT INTO search_fts (entity_type, entity_id, title, body) '
        "VALUES ('annotation', 'ann_1', '', 'Deus sive Natura')",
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
}
