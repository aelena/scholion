import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'book.dart';
import 'library_database.dart';

/// Reads and writes books. Every write updates the row, the search index and
/// the sync outbox in one transaction.
class BookRepository {
  const BookRepository(this._database);

  final LibraryDatabase _database;
  Database get _db => _database.db;

  static const _select =
      'SELECT b.*, l.local_path, l.page_count FROM books b '
      'LEFT JOIN book_local l USING (book_id)';

  List<Book> all() => [for (final row in _db.select(_select)) _fromRow(row)];

  Book? byId(String id) {
    final rows = _db.select('$_select WHERE b.book_id = ?', [id]);
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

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

  /// Saves the details the user can edit.
  void saveDetails(Book book) => _database.write((hlc) {
    _db
      ..execute(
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
      )
      ..execute(
        "DELETE FROM search_fts WHERE entity_type = 'book' AND entity_id = ?",
        [book.id],
      );
    _index(book);
    _database.queueUpload('books/${book.id}/meta.json', hlc);
  });

  void _index(Book book) => _db.execute(
    'INSERT INTO search_fts (entity_type, entity_id, title, body) '
    "VALUES ('book', ?, ?, ?)",
    [
      book.id,
      book.title,
      [...book.authors, ?book.series, ...book.tags, ...book.topics].join('\n'),
    ],
  );

  /// The books whose details, highlights or notes hold a word starting with
  /// each word of [query]. Null when there is nothing to search for.
  Set<String>? search(String query) {
    // Quoted, so nothing the user types is read as search syntax.
    final match = [
      for (final word in query.split(RegExp(r'\s+')))
        if (word.contains(RegExp(r'[\p{L}\p{N}]', unicode: true)))
          '"${word.replaceAll('"', '""')}"*',
    ].join(' AND ');
    if (match.isEmpty) return null;
    final rows = _db.select(
      'SELECT DISTINCT coalesce(a.book_id, f.entity_id) AS book_id '
      'FROM search_fts f LEFT JOIN annotations a ON a.id = f.entity_id '
      "WHERE search_fts MATCH ? AND f.entity_type IN ('book', 'annotation')",
      [match],
    );
    return {for (final row in rows) row['book_id'] as String};
  }

  static Book _fromRow(Row row) {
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
      isOnDevice: row['local_path'] != null,
    );
  }
}
