import 'dart:io';
import 'dart:math';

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
    for (final query in [
      // Every step of typing a common word, then two words together.
      for (var i = 1; i <= _word(0).length; i++) _word(0).substring(0, i),
      '${_word(1)} ${_word(2)}',
      'author 42',
    ]) {
      watch.reset();
      final found = library.search(query)!;
      if (watch.elapsedMilliseconds > slowest.$1) {
        slowest = (watch.elapsedMilliseconds, query);
      }
      expect(found, isNotEmpty, reason: query);
    }
    var saved = 0;
    // The first write of a session also creates SQLite's log file, once, and
    // takes as long as the disk does. The second shows what every edit costs.
    for (final title in ['New', 'Newer']) {
      final book = library.books.first;
      watch.reset();
      library.save(
        book.withDetails(
          title: title,
          authors: book.authors,
          year: book.year,
          series: null,
          tags: const [],
          topics: const [],
        ),
      );
      saved = watch.elapsedMilliseconds;
    }
    library.dispose();
    printOnFailure('open $opened ms, search $slowest, save $saved ms');

    expect(opened, lessThan(2000));
    expect(slowest.$1, lessThan(100));
    expect(saved, lessThan(100));
  });
}

/// One of 5,000 invented words. Like real ones they begin in many ways.
String _word(int number) {
  const starts = 'bcdfghjklmnprstvwz';
  const vowels = 'aeiou';
  final out = StringBuffer();
  for (var left = number * 7919 + 90; left > 0; left ~/= 90) {
    out
      ..write(starts[left % 90 ~/ 5])
      ..write(vowels[left % 5]);
  }
  return '$out';
}

void _fill(LibraryDatabase database) {
  final random = Random(1);
  // Low numbers come up far more often, as common words do.
  String words() => [
    for (var i = 0; i < 25; i++)
      _word((5000 * pow(random.nextDouble(), 4)).toInt()),
  ].join(' ');
  database.write((hlc) {
    final book = database.db.prepare(
      'INSERT INTO books (book_id, sha256, format, title, authors_json, '
      "topics_json, updated_hlc) VALUES (?1, ?1, 'pdf', ?2, ?3, ?4, '')",
    );
    final mark = database.db.prepare(
      'INSERT INTO annotations (id, book_id, kind, text, note_md, color, '
      "anchor_json, created_at, updated_hlc) VALUES (?, ?, 'highlight', "
      "'Read not to contradict', 'Weigh', 'ochre', "
      '\'{"type":"pdf","page_index":4,"rects":[]}\', \'\', \'\')',
    );
    for (var i = 0; i < 5000; i++) {
      final (id, title, author) = ('bk_$i', words(), 'Author $i');
      book.execute([id, title, '["$author"]', '["topic ${i % 40}"]']);
      database.index(
        entityType: 'book',
        entityId: id,
        bookId: id,
        title: title,
        body: author,
      );
      for (var j = 0; j < 10; j++) {
        mark.execute(['ann_$i-$j', id]);
        database.index(
          entityType: 'annotation',
          entityId: 'ann_$i-$j',
          bookId: id,
          title: '',
          body: words(),
        );
      }
    }
    book.close();
    mark.close();
  });
  database.close();
}
