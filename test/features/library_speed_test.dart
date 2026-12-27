import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/book_files.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/features/library/library_controller.dart';
import 'package:scholion/features/library/library_filter.dart';

/// The targets from docs/SPEC.md, section 8, on a generated library.
void main() {
  test('5,000 books and 50,000 annotations open and search in time', () async {
    final folder = Directory.systemTemp.createTempSync('scholion');
    addTearDown(() => folder.deleteSync(recursive: true));
    final path = '${folder.path}/library.db';
    _fill(await LibraryDatabase.open(path));

    final watch = Stopwatch()..start();
    final library = LibraryController(
      await LibraryDatabase.open(path),
      BookFiles(folder),
    );
    detailFiltersOf(library.books);
    final opened = watch.elapsedMilliseconds;
    expect(library.books, hasLength(5000));

    var slowest = (0, '');
    for (final query in ['w', 'wo', 'word12', 'word7 word8', 'author 42']) {
      watch.reset();
      final found = library.search(query)!;
      if (watch.elapsedMilliseconds > slowest.$1) {
        slowest = (watch.elapsedMilliseconds, query);
      }
      expect(found, isNotEmpty, reason: query);
    }
    watch.reset();
    final book = library.books.first;
    library.save(
      book.withDetails(
        title: 'New',
        authors: book.authors,
        year: book.year,
        series: null,
        tags: const [],
        topics: const [],
      ),
    );
    final saved = watch.elapsedMilliseconds;
    library.dispose();
    printOnFailure('open $opened ms, search $slowest, save $saved ms');

    expect(opened, lessThan(2000));
    expect(slowest.$1, lessThan(100));
    expect(saved, lessThan(100));
  });
}

void _fill(LibraryDatabase database) {
  String words(int seed) =>
      [for (var i = 0; i < 25; i++) 'word${(seed * 31 + i * i * 7) % 3000}']
          .join(' ');
  database.write((hlc) {
    final db = database.db;
    final book = db.prepare(
      'INSERT INTO books (book_id, sha256, format, title, authors_json, '
      "topics_json, updated_hlc) VALUES (?1, ?1, 'pdf', ?2, ?3, ?4, '')",
    );
    final note = db.prepare(
      'INSERT INTO annotations (id, book_id, kind, text, anchor_json, '
      "created_at, updated_hlc) VALUES (?, ?, 'highlight', ?, '{}', '', '')",
    );
    final index = db.prepare(
      'INSERT INTO search_fts (entity_type, entity_id, title, body) '
      'VALUES (?, ?, ?, ?)',
    );
    for (var i = 0; i < 5000; i++) {
      final (id, title, author) = ('bk_$i', 'Title ${words(i)}', 'Author $i');
      book.execute([id, title, '["$author"]', '["topic ${i % 40}"]']);
      index.execute(['book', id, title, author]);
      for (var j = 0; j < 10; j++) {
        final text = words(i * 10 + j);
        note.execute(['ann_$i-$j', id, text]);
        index.execute(['annotation', 'ann_$i-$j', '', text]);
      }
    }
    for (final statement in [book, note, index]) {
      statement.close();
    }
  });
  database.close();
}
