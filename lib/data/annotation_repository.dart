import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import 'annotation.dart';
import 'library_database.dart';
import 'zettel.dart';
import 'zettel_repository.dart';

/// Reads and writes highlights, notes and ink. Every write updates the rows,
/// the search index and the sync outbox in one transaction.
class AnnotationRepository {
  const AnnotationRepository(this._database);

  final LibraryDatabase _database;
  Database get _db => _database.db;

  /// How long a deletion waits before it may leave this device, so that it can
  /// be undone first.
  static const undoTime = Duration(seconds: 10);

  /// Oldest first.
  List<Annotation> ofBook(String bookId) => [
    for (final row in _db.select(
      'SELECT a.*, i.payload FROM annotations a '
      'LEFT JOIN ink i ON i.annotation_id = a.id '
      'WHERE a.book_id = ? ORDER BY a.id',
      [bookId],
    ))
      _fromRow(row),
  ];

  /// Writes [saved], new or changed, and deletes [deleted], all or nothing.
  /// Notes lose their citations of what is deleted, which are returned. To undo
  /// a deletion, pass them as [cited], and as [notes] any that went with it.
  List<RemovedCitation> apply({
    Iterable<Annotation> saved = const [],
    Iterable<Annotation> deleted = const [],
    Iterable<RemovedCitation> cited = const [],
    Iterable<Zettel> notes = const [],
  }) => _database.write((hlc) {
    final later = DateTime.now().add(undoTime);
    final zettels = ZettelRepository(_database);
    for (final annotation in saved) {
      _save(annotation, hlc, later);
    }
    for (final note in notes) {
      zettels.restoreWithin(note, hlc);
    }
    zettels.reciteWithin(cited, hlc);
    final removed = <RemovedCitation>[];
    for (final annotation in deleted) {
      removed.addAll(
        zettels.unciteWithin(annotation.id, hlc, notBefore: later),
      );
      _delete(annotation, hlc, later);
    }
    return removed;
  });

  void _save(Annotation it, String hlc, DateTime later) {
    _db.execute(
      'INSERT INTO annotations (id, book_id, kind, text, note_md, '
      'llm_enrichment_json, color, anchor_json, ink_ref, needs_review, '
      'extra_json, created_at, updated_hlc) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT (id) DO UPDATE SET text = excluded.text, '
      'note_md = excluded.note_md, '
      'llm_enrichment_json = excluded.llm_enrichment_json, '
      'color = excluded.color, anchor_json = excluded.anchor_json, '
      'ink_ref = excluded.ink_ref, needs_review = excluded.needs_review, '
      'extra_json = excluded.extra_json, updated_hlc = excluded.updated_hlc',
      [
        it.id,
        it.bookId,
        it.kind.name,
        it.text,
        it.note,
        it.enrichmentJson,
        it.colorName,
        it.anchorJson,
        it.inkRef,
        it.needsReview ? 1 : 0,
        it.extraJson,
        it.createdAt,
        hlc,
      ],
    );
    if ((it.ink, it.inkRef) case (final payload?, final path?)) {
      _db.execute('INSERT OR REPLACE INTO ink VALUES (?, ?)', [it.id, payload]);
      _database.queueUpload(path, hlc);
    }
    _database
      ..index(
        entityType: 'annotation',
        entityId: it.id,
        bookId: it.bookId,
        title: '',
        body: [?it.text, ?it.note].join('\n'),
      )
      ..queueUpload(_path(it), hlc);
    // Undoing a deletion takes its tombstone back.
    _db.execute('DELETE FROM tombstones WHERE id = ?', [it.id]);
    if (_db.updatedRows > 0) {
      // Another deletion may still be waiting to be undone.
      _database.queueUpload(_tombstones, hlc, notBefore: later);
    }
  }

  void _delete(Annotation it, String hlc, DateTime later) {
    _db
      ..execute('DELETE FROM annotations WHERE id = ?', [it.id])
      ..execute(
        'INSERT OR REPLACE INTO tombstones '
        '(id, kind, book_id, device_id, deleted_hlc) VALUES (?, ?, ?, ?, ?)',
        [it.id, 'annotation', it.bookId, _database.deviceId, hlc],
      );
    _database
      ..unindex(entityType: 'annotation', entityId: it.id)
      // In this order, so that a deletion cut short still completes.
      ..queueUpload(_tombstones, hlc, notBefore: later)
      ..queueDelete(_path(it), hlc, notBefore: later);
    if (it.inkRef case final ink?) {
      _database.queueDelete(ink, hlc, notBefore: later);
    }
  }

  String get _tombstones => _database.tombstonesPath;

  static String _path(Annotation it) =>
      'annotations/${it.bookId}/${it.id}.json';

  static Annotation _fromRow(Row row) {
    final anchor = row['anchor_json'] as String;
    return Annotation(
      id: row['id'] as String,
      bookId: row['book_id'] as String,
      kind: AnnotationKind.values.byName(row['kind'] as String),
      text: row['text'] as String?,
      note: row['note_md'] as String?,
      colorName: row['color'] as String?,
      anchorJson: anchor,
      anchor: PdfAnchor.tryParse(anchor),
      inkRef: row['ink_ref'] as String?,
      ink: row['payload'] as Uint8List?,
      enrichmentJson: row['llm_enrichment_json'] as String?,
      needsReview: row['needs_review'] == 1,
      extraJson: row['extra_json'] as String?,
      createdAt: row['created_at'] as String,
    );
  }
}
