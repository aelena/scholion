import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'annotation.dart';
import 'book.dart';
import 'book_text.dart';
import 'library_database.dart';
import 'reading_position.dart';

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
    return [for (final row in _db.select(_select)) _fromRow(row, marks)];
  }

  Book? byId(String id) {
    final rows = _db.select('$_select WHERE b.book_id = ?', [id]);
    return rows.isEmpty ? null : _fromRow(rows.first, _marks(id));
  }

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
        'count(note_md) AS noted FROM annotations WHERE true $where '
        'GROUP BY book_id',
        only,
      ))
        row['book_id'] as String: (
          highlights: row['marked'] as int,
          notes: row['noted'] as int,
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

  static Book _fromRow(Row row, Map<String, _Marks> marks) {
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
      highlightCount: marked?.highlights ?? 0,
      noteCount: marked?.notes ?? 0,
      recentMarks: marked?.recent ?? const [],
    );
  }
}

typedef _Marks = ({int highlights, int notes, List<Mark> recent});
