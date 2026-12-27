import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/book_repository.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/reading_position.dart';

void main() {
  test('a position survives being stored', () {
    for (final zoom in [null, 1.5]) {
      final stored = jsonEncode(
        PdfPosition(pageIndex: 11, y: 0.25, zoom: zoom).toJson(),
      );
      final read = ReadingPosition.tryParse(stored)! as PdfPosition;
      expect((read.pageIndex, read.pageNumber), (11, 12));
      expect((read.y, read.zoom), (0.25, zoom));
    }
  });

  test('the place in an e-book survives being stored', () {
    const position = EpubPosition(
      cfi: 'epubcfi(/6/6!/4/8,/1:0,/1:9)',
      pageNumber: 6,
      pageCount: 20,
    );
    final read =
        ReadingPosition.tryParse(jsonEncode(position.toJson()))!
            as EpubPosition;
    expect((read.cfi, read.pageNumber, read.pageCount), (position.cfi, 6, 20));
  });

  test('anything unreadable counts as no position', () {
    for (final json in [
      null,
      '',
      'oops',
      '[]',
      '{}',
      '{"type":"epub","page_index":1,"y":0}',
      '{"type":"pdf","page_index":-1,"y":0}',
      '{"type":"pdf","page_index":"1","y":0}',
    ]) {
      expect(ReadingPosition.tryParse(json), isNull, reason: json);
    }
  });

  group('in the library', () {
    late LibraryDatabase database;
    late BookRepository books;
    setUp(() async {
      database = await LibraryDatabase.open(null);
      books = BookRepository(database)
        ..add(
          const Book(
            id: 'bk_1',
            title: 'The Essays',
            authors: [],
            year: null,
            format: BookFormat.pdf,
            pageCount: 21,
          ),
          sha256: 'x',
          localPath: 'books/bk_1/file.pdf',
        );
    });
    tearDown(() => database.close());

    test('the place is kept on this device and nothing is uploaded', () {
      List<Object?> outbox() => [
        for (final row in database.db.select('SELECT * FROM sync_outbox'))
          row.values,
      ];
      final before = outbox();
      expect(books.position('bk_1'), isNull);
      books.savePosition(
        'bk_1',
        const PdfPosition(pageIndex: 6, y: 0.5),
        openedAt: DateTime.utc(2026, 12, 27, 10),
      );
      expect(books.position('bk_1')!.pageNumber, 7);
      expect(books.byId('bk_1')!.currentPage, 7);
      expect(
        database.db
            .select('SELECT last_opened_at FROM book_local')
            .single['last_opened_at'],
        '2026-12-27T10:00:00.000Z',
      );
      expect(outbox(), before);
    });

    test('a book knows its file, one that is not here has none', () {
      expect(books.localPath('bk_1'), 'books/bk_1/file.pdf');
      expect(books.localPath('bk_2'), isNull);
      expect(books.position('bk_2'), isNull);
    });
  });
}
