import 'package:flutter/services.dart';
import 'package:sqlite3/sqlite3.dart';

import 'hlc.dart';

/// Numbered migrations, in order. Add new ones at the end, and never edit one
/// that has reached `main`.
const _migrations = [
  'docs/schema/001_init.sql',
  'docs/schema/002_local_state.sql',
  'docs/schema/003_ink.sql',
  'docs/schema/004_graph.sql',
];

/// The library was written by a newer version of the app.
class NewerLibrary implements Exception {
  const NewerLibrary();
}

/// The SQLite database behind the library, brought up to date when opened.
class LibraryDatabase {
  LibraryDatabase._(this.db, this._clock);

  /// Opens the database at [path], or one in memory when it is null.
  static Future<LibraryDatabase> open(String? path) async {
    final scripts = [
      for (final asset in _migrations)
        await rootBundle.loadString(asset, cache: false),
    ];
    final db = path == null ? sqlite3.openInMemory() : sqlite3.open(path);
    try {
      db
        ..execute('PRAGMA busy_timeout = 5000')
        ..execute('PRAGMA journal_mode = WAL')
        // Waiting for the disk on every write would hold up the interface. A
        // crash of the app loses nothing this way. A power cut can lose the last
        // few changes, but never damages the library.
        ..execute('PRAGMA synchronous = NORMAL')
        ..execute('PRAGMA foreign_keys = ON');
      _migrate(db, scripts);
      return LibraryDatabase._(db, _loadClock(db));
    } catch (_) {
      db.close();
      rethrow;
    }
  }

  final Database db;
  Hlc _clock;

  static void _migrate(Database db, List<String> scripts) {
    // The lock comes first, so two windows never migrate at the same time.
    db.execute('BEGIN IMMEDIATE');
    try {
      final version = db.userVersion;
      if (version > scripts.length) throw const NewerLibrary();
      for (final script in scripts.skip(version)) {
        db.execute(script);
      }
      if (version < scripts.length) db.userVersion = scripts.length;
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  static Hlc _loadClock(Database db) {
    db.execute("INSERT OR IGNORE INTO local_state VALUES ('device_id', ?)", [
      newDeviceId(),
    ]);
    final state = {
      for (final row in db.select('SELECT key, value FROM local_state'))
        row['key'] as String: row['value'] as String,
    };
    final last = state['last_hlc'];
    return last == null ? Hlc(0, 0, state['device_id']!) : Hlc.parse(last);
  }

  /// Runs [write] in one transaction, stamped with a new clock value. If it
  /// throws, nothing is kept.
  T write<T>(T Function(String hlc) write) {
    final next = _clock.next(DateTime.now());
    db.execute('BEGIN IMMEDIATE');
    try {
      final result = write('$next');
      db
        ..execute("INSERT OR REPLACE INTO local_state VALUES ('last_hlc', ?)", [
          '$next',
        ])
        ..execute('COMMIT');
      _clock = next;
      return result;
    } catch (_) {
      if (!db.autocommit) db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// How the user left something on this device, such as the pen. Never synced.
  String? setting(String name) =>
      db.select('SELECT value FROM local_state WHERE key = ?', [
            'setting_$name',
          ]).firstOrNull?['value']
          as String?;

  void keepSetting(String name, String value) => db.execute(
    'INSERT OR REPLACE INTO local_state VALUES (?, ?)',
    ['setting_$name', value],
  );

  /// The random name of this device.
  String get deviceId => _clock.deviceId;

  /// The synced file that says what was deleted on this device.
  String get tombstonesPath => 'tombstones/$deviceId.json';

  /// Queues [logicalPath] for upload, not before [notBefore]. Call it inside
  /// [write]. A path already waiting moves to the end instead of being sent
  /// twice.
  void queueUpload(String logicalPath, String hlc, {DateTime? notBefore}) =>
      _queue('put', logicalPath, hlc, notBefore);

  /// Queues this device's list of deletions, which must leave before the
  /// deletions themselves. Call it inside [write].
  void queueTombstones(String hlc, {DateTime? notBefore}) =>
      queueUpload(tombstonesPath, hlc, notBefore: notBefore);

  /// Queues the deletion of [logicalPath], in place of anything that was
  /// waiting for it. Call it inside [write].
  void queueDelete(String logicalPath, String hlc, {DateTime? notBefore}) =>
      _queue('delete', logicalPath, hlc, notBefore);

  void _queue(String type, String path, String hlc, DateTime? notBefore) => db
    ..execute('DELETE FROM sync_outbox WHERE logical_path = ?', [path])
    ..execute(
      'INSERT INTO sync_outbox (op_type, logical_path, not_before, '
      'created_hlc) VALUES (?, ?, ?, ?)',
      [type, path, notBefore?.toUtc().toIso8601String(), hlc],
    );

  /// Makes the words of a book, annotation or zettel searchable, replacing what
  /// was indexed for it before. Call it inside [write].
  void index({
    required String entityType,
    required String entityId,
    required String? bookId,
    required String title,
    required String body,
  }) {
    final known = db.select(
      'SELECT id FROM search_entries WHERE entity_type = ? AND entity_id = ?',
      [entityType, entityId],
    );
    final int id;
    if (known.isEmpty) {
      db.execute(
        'INSERT INTO search_entries (entity_type, entity_id, book_id) '
        'VALUES (?, ?, ?)',
        [entityType, entityId, bookId],
      );
      id = db.lastInsertRowId;
    } else {
      id = known.first['id'] as int;
      db.execute('DELETE FROM search_fts WHERE rowid = ?', [id]);
    }
    db.execute('INSERT INTO search_fts (rowid, title, body) VALUES (?, ?, ?)', [
      id,
      title,
      body,
    ]);
  }

  /// Takes something out of the search. Call it inside [write].
  void unindex({required String entityType, required String entityId}) => db
    ..execute(
      'DELETE FROM search_fts WHERE rowid IN (SELECT id FROM search_entries '
      'WHERE entity_type = ? AND entity_id = ?)',
      [entityType, entityId],
    )
    ..execute(
      'DELETE FROM search_entries WHERE entity_type = ? AND entity_id = ?',
      [entityType, entityId],
    );

  void close() => db.close();
}

/// [query] as FTS5 reads it: a word starting with each word of it. Null when
/// there is nothing to search for.
String? searchTerms(String query) {
  // Quoted, so nothing the user types is read as search syntax.
  final match = [
    for (final word in query.split(RegExp(r'\s+')))
      if (word.contains(RegExp(r'[\p{L}\p{N}]', unicode: true)))
        '"${word.replaceAll('"', '""')}"*',
  ].join(' AND ');
  return match.isEmpty ? null : match;
}
