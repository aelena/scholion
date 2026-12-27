import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'annotation.dart';
import 'book.dart';
import 'book_text.dart';
import 'library_database.dart';
import 'reading_position.dart';
import 'zettel_repository.dart';

/// Reads and writes books. Every write updates the row, the search index and
/// the sync outbox in one transaction.
class BookRepository {
  const BookRepository(this._database);

  final LibraryDatabase _database;
  Database get _db => _database.db;

  static const _select =
      'SELECT b.*, l.local_path, l.page_count, '
      'l.position_json FROM books b '
      'LEFT JOIN book_local l USING (book_id)';

  List<Book> all() {
    final marks = _marks();
    final waiting = _waiting();
    return [
      for (final row in _db.select(_select)) _fromRow(row, marks, waiting),
    ];
  }

  Book? byId(String id) {
    final rows = _db.select('$_select WHERE b.book_id = ?', [id]);
    return rows.isEmpty ? null : _fromRow(rows.first, _marks(id), _waiting());
  }

  /// The book files that still have to be uploaded.
  Set<String> _waiting() => {
    for (final row in _db.select(
      "SELECT logical_path FROM sync_outbox WHERE op_type = 'put' "
      "AND logical_path GLOB 'books/*/file.*'",
    ))
      row['logical_path'] as String,
  };

  /// What is marked in each book, or only in the book [id].
  Map<String, _Marks> _marks([String? id]) {
    final where = id == null ? '' : 'AND book_id = ?';
    final only = [?id];
    final recent = <String, List<Mark>>{};
    for (final row in _db.select(
      'SELECT book_id, text, anchor_json FROM (SELECT *, row_number() OVER '
      '(PARTITION BY book_id ORDER BY id DESC) AS age FROM annotations '
      "WHERE kind = 'highlight' AND text IS NOT NULL $where) "
      'WHERE age <= $_recentMarks ORDER BY age',
      only,
    )) {
      final place = switch (Anchor.tryParse(row['anchor_json'] as String)) {
        PdfAnchor(:final pageIndex) => 'p. ${pageIndex + 1}',
        EpubAnchor() || null => '',
      };
      (recent[row['book_id'] as String] ??= []).add(
        Mark(row['text'] as String, place),
      );
    }
    return {
      for (final row in _db.select(
        "SELECT book_id, count(*) FILTER (WHERE kind = 'highlight') AS marked, "
        "count(*) FILTER (WHERE kind = 'ink') AS drawn, count(*) AS total, "
        'count(note_md) AS noted FROM annotations WHERE true $where '
        'GROUP BY book_id',
        only,
      ))
        row['book_id'] as String: (
          highlights: row['marked'] as int,
          notes: row['noted'] as int,
          ink: row['drawn'] as int,
          total: row['total'] as int,
          recent: recent[row['book_id']] ?? const [],
        ),
    };
  }

  static const _recentMarks = 3;

  /// Adds a book whose file is at [localPath], relative to the library folder.
  void add(Book book, {required String sha256, required String localPath}) =>
      _database.write((hlc) {
        _db
          ..execute(
            'INSERT INTO books (book_id, sha256, format, title, authors_json, '
            'year, series, tags_json, topics_json, updated_hlc) '
            'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            [
              book.id,
              sha256,
              book.format.name,
              book.title,
              jsonEncode(book.authors),
              book.year,
              book.series,
              jsonEncode(book.tags),
              jsonEncode(book.topics),
              hlc,
            ],
          )
          ..execute(
            'INSERT INTO book_local (book_id, local_path, page_count) '
            'VALUES (?, ?, ?)',
            [book.id, localPath, book.pageCount],
          );
        _index(book);
        _database
          ..queueUpload(localPath, hlc)
          ..queueUpload('books/${book.id}/meta.json', hlc);
        // Adding a deleted book again brings it back.
        _db.execute('DELETE FROM tombstones WHERE id = ?', [book.id]);
        if (_db.updatedRows > 0) _database.queueTombstones(hlc);
      });

  /// Records that a known book's file is now on this device. Nothing syncs,
  /// because the file is the same everywhere.
  void setLocalFile(String id, {required String localPath, int? pageCount}) =>
      _db.execute(
        'INSERT INTO book_local (book_id, local_path, page_count) '
        'VALUES (?1, ?2, ?3) ON CONFLICT (book_id) '
        'DO UPDATE SET local_path = ?2, page_count = ?3',
        [id, localPath, pageCount],
      );

  /// Records that a book's file is no longer on this device. Its details, its
  /// place and everything marked in it stay. Nothing syncs.
  void clearLocalFile(String id) => _db.execute(
    'UPDATE book_local SET local_path = NULL WHERE book_id = ?',
    [id],
  );

  /// Deletes a book and everything marked in it, here and, once synced, on all
  /// devices. The user's own notes and projects stay, without it.
  void delete(String id) => _database.write((hlc) {
    final book = _db.select('SELECT format FROM books WHERE book_id = ?', [
      id,
    ]).firstOrNull;
    if (book == null) return;
    final marks = _db.select(
      'SELECT id, ink_ref FROM annotations WHERE book_id = ?',
      [id],
    );
    final notes = ZettelRepository(_database);
    for (final mark in marks) {
      notes.unciteWithin(mark['id'] as String, hlc);
    }
    notes.dropBookWithin(id, hlc);
    for (final (entity, type) in [
      for (final mark in marks) (mark['id'] as String, 'annotation'),
      (id, 'book'),
    ]) {
      _database.unindex(entityType: type, entityId: entity);
      // One for each annotation too. Otherwise adding the book again would
      // bring back what another device still has.
      _db.execute(
        'INSERT OR REPLACE INTO tombstones '
        '(id, kind, book_id, device_id, deleted_hlc) VALUES (?, ?, ?, ?, ?)',
        [entity, type, id, _database.deviceId, hlc],
      );
    }
    // Takes annotations, ink and the place on this device along.
    _db.execute('DELETE FROM books WHERE book_id = ?', [id]);
    // Tombstones first, so that a deletion cut short still completes.
    _database.queueTombstones(hlc);
    for (final mark in marks) {
      _database.queueDelete('annotations/$id/${mark['id']}.json', hlc);
      if (mark['ink_ref'] case final String ink) {
        _database.queueDelete(ink, hlc);
      }
    }
    _database
      ..queueDelete('books/$id/file.${book['format']}', hlc)
      ..queueDelete('books/$id/meta.json', hlc);
  });

  /// The place of a book's file relative to the library folder, or null when it
  /// is not on this device.
  String? localPath(String id) =>
      _db.select('SELECT local_path FROM book_local WHERE book_id = ?', [
            id,
          ]).firstOrNull?['local_path']
          as String?;

  ReadingPosition? position(String id) => ReadingPosition.tryParse(
    _db.select('SELECT position_json FROM book_local WHERE book_id = ?', [
          id,
        ]).firstOrNull?['position_json']
        as String?,
  );

  /// Remembers where the user is in a book. Kept per device, so nothing syncs.
  void savePosition(
    String id,
    ReadingPosition position, {
    required DateTime openedAt,
  }) => _db.execute(
    // An e-book says how long it is only once it is open.
    'UPDATE book_local SET position_json = ?, last_opened_at = ?, '
    'page_count = coalesce(?, page_count) WHERE book_id = ?',
    [
      jsonEncode(position.toJson()),
      openedAt.toUtc().toIso8601String(),
      switch (position) {
        EpubPosition(:final pageCount) => pageCount,
        PdfPosition() => null,
      },
      id,
    ],
  );

  /// How the user likes the text of e-books on this device.
  BookText get text => BookText.parse(
    _db
            .select("SELECT value FROM local_state WHERE key = 'book_text'")
            .firstOrNull?['value']
        as String?,
  );

  void saveText(BookText text) => _db.execute(
    "INSERT OR REPLACE INTO local_state VALUES ('book_text', ?)",
    [text.toJson()],
  );

  /// Saves the details the user can edit.
  void saveDetails(Book book) => _database.write((hlc) {
    _db.execute(
      'UPDATE books SET title = ?, authors_json = ?, year = ?, series = ?, '
      'tags_json = ?, topics_json = ?, updated_hlc = ? WHERE book_id = ?',
      [
        book.title,
        jsonEncode(book.authors),
        book.year,
        book.series,
        jsonEncode(book.tags),
        jsonEncode(book.topics),
        hlc,
        book.id,
      ],
    );
    _index(book);
    _database.queueUpload('books/${book.id}/meta.json', hlc);
  });

  void _index(Book book) => _database.index(
    entityType: 'book',
    entityId: book.id,
    bookId: book.id,
    title: book.title,
    body: [
      ...book.authors,
      ?book.series,
      ...book.tags,
      ...book.topics,
    ].join('\n'),
  );

  /// The books whose details, highlights or notes hold a word starting with
  /// each word of [query]. Null when there is nothing to search for.
  Set<String>? search(String query) {
    final match = searchTerms(query);
    if (match == null) return null;
    final rows = _db.select(
      'SELECT DISTINCT e.book_id FROM search_fts f '
      'JOIN search_entries e ON e.id = f.rowid '
      'WHERE search_fts MATCH ? AND e.book_id IS NOT NULL',
      [match],
    );
    return {for (final row in rows) row['book_id'] as String};
  }

  static Book _fromRow(
    Row row,
    Map<String, _Marks> marks,
    Set<String> waiting,
  ) {
    final marked = marks[row['book_id']];
    List<String> list(String column) =>
        List<String>.from(jsonDecode(row[column] as String) as List);
    return Book(
      id: row['book_id'] as String,
      title: row['title'] as String,
      authors: list('authors_json'),
      year: row['year'] as int?,
      series: row['series'] as String?,
      format: BookFormat.values.byName(row['format'] as String),
      pageCount: row['page_count'] as int?,
      tags: list('tags_json'),
      topics: list('topics_json'),
      currentPage: ReadingPosition.tryParse(row['position_json'] as String?)
          ?.pageNumber,
      isOnDevice: row['local_path'] != null,
      isUploaded: !waiting.contains(
        'books/${row['book_id']}/file.${row['format']}',
      ),
      highlightCount: marked?.highlights ?? 0,
      noteCount: marked?.notes ?? 0,
      inkCount: marked?.ink ?? 0,
      markCount: marked?.total ?? 0,
      recentMarks: marked?.recent ?? const [],
    );
  }
}

typedef _Marks = ({
  int highlights,
  int notes,
  int ink,
  int total,
  List<Mark> recent,
});
