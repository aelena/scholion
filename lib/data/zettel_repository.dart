import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'annotation.dart'
    show Anchor, EpubAnchor, HighlightColor, PdfAnchor, newUlid;
import 'annotation_repository.dart' show AnnotationRepository;
import 'idea_graph.dart';
import 'library_database.dart';
import 'note_text.dart';
import 'zettel.dart';

/// A note as a list shows it.
class ZettelEntry {
  const ZettelEntry({
    required this.id,
    required this.title,
    required this.excerpt,
    required this.changedAt,
    this.isTheme = false,
    this.isProject = false,
  });

  final String id;

  /// Empty when the user gave it none.
  final String title;
  final String excerpt;
  final DateTime changedAt;
  final bool isTheme;
  final bool isProject;

  String get name => title.isEmpty ? untitled : title;
}

/// Another note, and how the two are linked.
typedef LinkedNote = ({String id, String title, LinkRelation relation});

/// A cited highlight with what is needed to show and open it.
class CitedPassage {
  const CitedPassage({
    required this.annotationId,
    required this.bookId,
    required this.text,
    this.note,
    required this.bookTitle,
    required this.authors,
    required this.page,
    this.cfi,
    this.color,
  });

  final String annotationId;
  final String bookId;
  final String text;

  /// What the user wrote on the passage itself, or null.
  final String? note;
  final String bookTitle;
  final List<String> authors;

  /// Starts at 1. Null when this version cannot place it.
  final int? page;

  /// Where it is in an e-book, which has no pages of its own.
  final String? cfi;

  /// Null for one that this version does not know.
  final HighlightColor? color;

  /// The order of two passages of one book. What cannot be placed is last.
  static int inBook(CitedPassage a, CitedPassage b) => switch ((a, b)) {
    (CitedPassage(page: final a?), CitedPassage(page: final b?)) => a.compareTo(
      b,
    ),
    (CitedPassage(cfi: final a?), CitedPassage(cfi: final b?)) =>
      EpubAnchor.compare(a, b),
    _ => (a._isPlaced ? 0 : 1) - (b._isPlaced ? 0 : 1),
  };

  bool get _isPlaced => page != null || cfi != null;
}

/// A citation that was taken out of a note, and where it stood.
typedef RemovedCitation = ({String zettelId, int index, Citation citation});

/// Reads and writes notes. Every write updates the row, its edges, the search
/// index and the sync outbox in one transaction.
class ZettelRepository {
  const ZettelRepository(this._database);

  final LibraryDatabase _database;
  Database get _db => _database.db;

  /// The last changed first.
  List<ZettelEntry> all() => _entries(
    'SELECT id, title, substr(body_md, 1, $_excerptLength) AS body, '
    'tags_json, updated_hlc FROM zettels ORDER BY updated_hlc DESC',
  );

  static const _excerptLength = 400;

  List<ZettelEntry> _entries(String sql, [List<Object?> values = const []]) => [
    for (final row in _db.select(sql, values))
      ZettelEntry(
        id: row['id'] as String,
        title: row['title'] as String,
        excerpt: excerptOf(row['body'] as String),
        changedAt: DateTime.parse(
          (row['updated_hlc'] as String).substring(0, 24),
        ),
        isTheme: isThemeTagged(_tagsOf(row)),
        isProject: isProjectTagged(_tagsOf(row)),
      ),
  ];

  static List<String> _tagsOf(Row row) => switch (row['tags_json'] as String) {
    '[]' => const [],
    final tags => List<String>.from(jsonDecode(tags) as List),
  };

  Zettel? byId(String id) {
    final rows = _db.select('SELECT * FROM zettels WHERE id = ?', [id]);
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  /// Every note with all of its text, by title.
  List<Zettel> allInFull() => [
    for (final row in _db.select(
      'SELECT * FROM zettels ORDER BY title COLLATE NOCASE, id',
    ))
      _fromRow(row),
  ];

  /// Every note with the tag `project`, and the books it holds.
  List<Project> projects() => [
    for (final row in _db.select(
      "SELECT * FROM zettels WHERE tags_json LIKE '%$projectTag%' ORDER BY id",
    ))
      if (_fromRow(row) case final note when note.isProject)
        Project(id: note.id, title: note.title, books: note.books),
  ];

  /// `Francis Bacon, The Essays`. Null when the book is not known here.
  String? bookLabel(String bookId) {
    final book = _db.select(
      'SELECT title, authors_json FROM books WHERE book_id = ?',
      [bookId],
    ).firstOrNull;
    if (book == null) return null;
    return [
      ...List<String>.from(jsonDecode(book['authors_json'] as String) as List),
      book['title'] as String,
    ].join(', ');
  }

  String? titleOf(String id) =>
      _db.select('SELECT title FROM zettels WHERE id = ?', [
            id,
          ]).firstOrNull?['title']
          as String?;

  /// The notes that hold a word starting with each word of [query], the best
  /// first, and then those that cite such a highlight. Null when there is
  /// nothing to search for.
  List<ZettelEntry>? search(String query) {
    final match = searchTerms(query);
    if (match == null) return null;
    return _entries(
      'WITH found AS (SELECT e.entity_type AS type, e.entity_id AS id, '
      // A word in the title counts for more.
      'bm25(search_fts, 5.0, 1.0) AS rank FROM search_fts '
      'JOIN search_entries e ON e.id = search_fts.rowid '
      "WHERE search_fts MATCH ? AND e.entity_type <> 'book'), "
      "hits AS (SELECT id, 0 AS part, rank FROM found WHERE type = 'zettel' "
      'UNION ALL SELECT g.src_id, 1, f.rank FROM found f '
      "JOIN edges g ON g.dst_id = f.id AND g.relation = 'cites' "
      "WHERE f.type = 'annotation') "
      'SELECT z.id, z.title, substr(z.body_md, 1, $_excerptLength) AS body, '
      'z.tags_json, z.updated_hlc FROM zettels z JOIN '
      '(SELECT id, min(part) AS part, min(rank) AS rank FROM hits GROUP BY id) '
      'h USING (id) ORDER BY h.part, h.rank, z.updated_hlc DESC',
      [match],
    );
  }

  /// The notes that the note [id] links to. Those that are gone are left out.
  List<LinkedNote> linkedFrom(String id) => _linked(
    'SELECT z.id, z.title, e.relation FROM edges e '
    'JOIN zettels z ON z.id = e.dst_id WHERE e.src_id = ? '
    'ORDER BY z.title COLLATE NOCASE, z.id',
    id,
  );

  /// The notes that link to the note [id].
  List<LinkedNote> linkingTo(String id) => _linked(
    'SELECT z.id, z.title, e.relation FROM edges e '
    'JOIN zettels z ON z.id = e.src_id WHERE e.dst_id = ? '
    'ORDER BY z.title COLLATE NOCASE, z.id',
    id,
  );

  List<LinkedNote> _linked(String sql, String id) => [
    for (final row in _db.select(sql, [id]))
      (
        id: row['id'] as String,
        title: row['title'] as String,
        relation: LinkRelation.of(row['relation']),
      ),
  ];

  /// The highlights that the note [id] cites, in its own order. Those that are
  /// not on this device yet are left out.
  List<CitedPassage> cited(String id) => [
    for (final source in byId(id)?.sources ?? const <Citation>[])
      for (final row in _db.select('$_passages WHERE a.id = ?', [
        source.annotationId,
      ]))
        _passage(row),
  ];

  static const _passages =
      'SELECT a.id, a.book_id, a.text, a.note_md, a.anchor_json, a.color, '
      'b.title, b.authors_json FROM annotations a JOIN books b USING (book_id)';

  static CitedPassage _passage(Row row) {
    final anchor = Anchor.tryParse(row['anchor_json'] as String);
    return CitedPassage(
      annotationId: row['id'] as String,
      bookId: row['book_id'] as String,
      text: (row['text'] ?? row['note_md'] ?? '') as String,
      note: row['text'] == null ? null : row['note_md'] as String?,
      bookTitle: row['title'] as String,
      authors: List<String>.from(
        jsonDecode(row['authors_json'] as String) as List,
      ),
      page: switch (anchor) {
        PdfAnchor(:final pageIndex) => pageIndex + 1,
        // The pages of an e-book depend on how it is counted.
        EpubAnchor() || null => null,
      },
      cfi: anchor is EpubAnchor ? anchor.cfi : null,
      color: HighlightColor.values.asNameMap()[row['color']],
    );
  }

  /// The themes with their quotes, and the notes that touch them. Read from
  /// the edges alone, so it is the same after they are made again.
  IdeaGraph ideas() {
    final notes = {
      for (final row in _db.select('SELECT id, title, tags_json FROM zettels'))
        row['id'] as String: (
          title: row['title'] as String,
          isTheme: isThemeTagged(_tagsOf(row)),
        ),
    };
    final cited = <String, List<String>>{};
    final links = <GraphLink>[];
    for (final row in _db.select(
      'SELECT src_id, dst_id, relation FROM edges '
      'ORDER BY src_id, dst_id, relation',
    )) {
      final from = row['src_id'] as String;
      final to = row['dst_id'] as String;
      if (row['relation'] == 'cites') {
        (cited[from] ??= []).add(to);
      } else if (notes.containsKey(from) && notes.containsKey(to)) {
        links.add((
          from: from,
          to: to,
          relation: LinkRelation.of(row['relation']),
        ));
      }
    }
    final passages = {
      for (final row in _db.select(
        '$_passages WHERE a.id IN '
        "(SELECT dst_id FROM edges WHERE relation = 'cites')",
      ))
        row['id'] as String: _passage(row),
    };
    return IdeaGraph(
      notes: [
        for (final MapEntry(key: id, value: note) in notes.entries)
          GraphNote(
            id: id,
            title: note.title,
            isTheme: note.isTheme,
            quotes: [
              for (final quote in cited[id] ?? const <String>[])
                if (passages.containsKey(quote)) quote,
            ],
          ),
      ],
      passages: passages,
      links: links,
    );
  }

  /// Highlights that share uncommon words with the quotes of a theme, the best
  /// first, without those that it has or that the user dismissed for it.
  List<Suggestion> suggestFor(String themeId, {int most = 3}) {
    final theme = byId(themeId);
    if (theme == null) return const [];
    final known = {for (final source in theme.sources) source.annotationId};
    final words = <String, String>{
      for (final word in uncommonWords(
        [
          theme.title,
          for (final passage in cited(themeId)) passage.text,
        ].join(' '),
      ))
        stemOf(word): word,
    };
    final dismissed = {
      for (final row in _db.select(
        'SELECT annotation_id FROM dismissed_suggestions WHERE zettel_id = ?',
        [themeId],
      ))
        row['annotation_id'] as String,
    };
    final find = _db.prepare(
      'SELECT e.entity_id AS id FROM search_fts '
      'JOIN search_entries e ON e.id = search_fts.rowid '
      "WHERE search_fts MATCH ? AND e.entity_type = 'annotation' "
      'LIMIT ${_commonFrom + 1}',
    );
    final scores = <String, double>{};
    final shared = <String, List<String>>{};
    try {
      for (final MapEntry(key: stem, value: word) in words.entries) {
        final hits = find.select(['"$stem"*']);
        // A word that is everywhere says nothing.
        if (hits.length > _commonFrom) continue;
        for (final hit in hits) {
          final id = hit['id'] as String;
          if (known.contains(id) || dismissed.contains(id)) continue;
          scores.update(
            id,
            (score) => score + 1 / hits.length,
            ifAbsent: () => 1 / hits.length,
          );
          (shared[id] ??= []).add(word);
        }
      }
    } finally {
      find.close();
    }
    final best = scores.keys.toList()
      ..sort((a, b) {
        final byScore = scores[b]!.compareTo(scores[a]!);
        return byScore != 0 ? byScore : a.compareTo(b);
      });
    return [
      for (final id in best.take(most))
        for (final row in _db.select('$_passages WHERE a.id = ?', [id]))
          (passage: _passage(row), words: shared[id]!),
    ];
  }

  /// In how many highlights a word may be, and still say something.
  static const _commonFrom = 30;

  /// Never suggests the highlight for this theme again. Kept on this device
  /// only, so it does not go into the sync outbox.
  void dismiss(String annotationId, {required String themeId}) =>
      _database.write(
        (_) => _db.execute(
          'INSERT OR IGNORE INTO dismissed_suggestions '
          '(annotation_id, zettel_id) VALUES (?, ?)',
          [annotationId, themeId],
        ),
      );

  /// The notes that cite each highlight of a book.
  Map<String, List<({String id, String title})>> citing(String bookId) {
    final notes = <String, List<({String id, String title})>>{};
    for (final row in _db.select(
      'SELECT a.id AS cited, z.id, z.title FROM annotations a '
      "JOIN edges e ON e.dst_id = a.id AND e.relation = 'cites' "
      'JOIN zettels z ON z.id = e.src_id WHERE a.book_id = ? ORDER BY z.id',
      [bookId],
    )) {
      (notes[row['cited'] as String] ??= []).add((
        id: row['id'] as String,
        title: row['title'] as String,
      ));
    }
    return notes;
  }

  /// Adds a note and returns it. It goes behind the note [continues] in its
  /// sequence. A project may start with some [books].
  Zettel add({
    String title = '',
    String body = '',
    List<String> tags = const [],
    Citation? source,
    String? continues,
    List<String> books = const [],
    bool isAutoCreated = false,
  }) {
    final now = DateTime.now().toUtc();
    final id = 'z_${newUlid(now)}';
    final note = Zettel(
      id: id,
      title: title,
      body: body,
      tags: tags,
      sources: [?source],
      links: _linksAfter(
        [
          if (continues != null) NoteLink.of(continues, LinkRelation.extending),
          for (final book in books) NoteLink.of(book, LinkRelation.related),
        ],
        before: '',
        after: body,
        self: id,
      ),
      isAutoCreated: isAutoCreated,
      createdAt: '${now.toIso8601String().substring(0, 19)}Z',
    );
    _database.write((hlc) => _put(note, hlc));
    return note;
  }

  /// Changes the text of a note. A link that [body] newly mentions is added,
  /// and one it no longer mentions is taken away.
  Zettel? edit(String id, {String? title, String? body, List<String>? tags}) =>
      _change(
        id,
        (note) => note.copyWith(
          title: title,
          body: body,
          tags: tags,
          links: body == null
              ? null
              : _linksAfter(
                  note.links,
                  before: note.body,
                  after: body,
                  self: id,
                ),
        ),
      );

  static List<NoteLink> _linksAfter(
    List<NoteLink> links, {
    required String before,
    required String after,
    required String self,
  }) {
    final mentioned = linkedIn(after)..remove(self);
    final dropped = linkedIn(before).difference(mentioned);
    final known = {for (final link in links) link.to};
    return [
      for (final link in links)
        if (!dropped.contains(link.to)) link,
      for (final id in mentioned)
        if (!known.contains(id)) NoteLink.of(id, LinkRelation.related),
    ];
  }

  Zettel? relate(String id, String to, LinkRelation relation) =>
      _change(id, (note) => _related(note, to, relation));

  static Zettel _related(Zettel note, String to, LinkRelation relation) {
    final first = note.links.where((link) => link.to == to).firstOrNull;
    if (first == null) return note;
    return note.copyWith(
      links: [
        for (final link in note.links)
          if (identical(link, first))
            link.withRelation(relation)
          else if (link.to != to)
            link,
      ],
    );
  }

  /// Links the note [id] to the note or book [to], or changes how they are
  /// linked. The text needs no mention of it.
  Zettel? link(String id, String to, LinkRelation relation) {
    if (id == to) return byId(id);
    return _change(
      id,
      (note) => note.links.any((link) => link.to == to)
          ? _related(note, to, relation)
          : note.copyWith(links: [...note.links, NoteLink.of(to, relation)]),
    );
  }

  /// Takes away the link to the note [to]. Where the text mentions it, the
  /// words stay as plain words.
  Zettel? unlink(String id, String to) => _change(
    id,
    (note) => note.links.every((link) => link.to != to)
        ? note
        : note.copyWith(
            body: withoutLinksTo(note.body, to, title: titleOf(to)),
            links: [
              for (final link in note.links)
                if (link.to != to) link,
            ],
          ),
  );

  Zettel? uncite(String id, String annotationId) => _change(
    id,
    (note) => note.sources.every((it) => it.annotationId != annotationId)
        ? note
        : note.copyWith(
            sources: [
              for (final source in note.sources)
                if (source.annotationId != annotationId) source,
            ],
          ),
  );

  Zettel? cite(String id, Citation source) => _change(
    id,
    (note) => note.sources.any((old) => old.annotationId == source.annotationId)
        ? note
        : note.copyWith(sources: [...note.sources, source]),
  );

  /// Every change by the user goes through here. Null when the note is gone.
  Zettel? _change(String id, Zettel Function(Zettel note) change) =>
      _database.write((hlc) {
        final note = byId(id);
        if (note == null) return null;
        final changed = change(note);
        if (identical(changed, note)) return note;
        final kept = changed.copyWith(isAutoCreated: false);
        _put(kept, hlc);
        return kept;
      });

  /// Deletes a note and returns it as it was, for [restore]. Links to it stay
  /// in the notes that have them, where they read as plain words.
  Zettel? delete(String id) => _database.write((hlc) {
    final note = byId(id);
    if (note == null) return null;
    final later = DateTime.now().add(AnnotationRepository.undoTime);
    _db
      ..execute('DELETE FROM zettels WHERE id = ?', [id])
      ..execute(
        'INSERT OR REPLACE INTO tombstones '
        '(id, kind, book_id, device_id, deleted_hlc) '
        "VALUES (?, 'zettel', NULL, ?, ?)",
        [id, _database.deviceId, hlc],
      );
    _database
      ..unindex(entityType: 'zettel', entityId: id)
      // In this order, so that a deletion cut short still completes.
      ..queueUpload(_database.tombstonesPath, hlc, notBefore: later)
      ..queueDelete(_path(id), hlc, notBefore: later);
    return note;
  });

  void restore(Zettel note) =>
      _database.write((hlc) => restoreWithin(note, hlc));

  // For use inside another repository's transaction.

  void restoreWithin(Zettel note, String hlc) {
    _put(note, hlc);
    _db.execute('DELETE FROM tombstones WHERE id = ?', [note.id]);
    if (_db.updatedRows > 0) {
      _database.queueUpload(
        _database.tombstonesPath,
        hlc,
        notBefore: DateTime.now().add(AnnotationRepository.undoTime),
      );
    }
  }

  /// Takes [annotationId] out of every note that cites it. Call it inside
  /// [LibraryDatabase.write], wherever an annotation is deleted.
  List<RemovedCitation> unciteWithin(
    String annotationId,
    String hlc, {
    DateTime? notBefore,
  }) {
    final removed = <RemovedCitation>[];
    for (final row in _db.select(
      "SELECT src_id FROM edges WHERE dst_id = ? AND relation = 'cites'",
      [annotationId],
    )) {
      final note = byId(row['src_id'] as String)!;
      final kept = <Citation>[];
      for (final (index, source) in note.sources.indexed) {
        if (source.annotationId == annotationId) {
          removed.add((zettelId: note.id, index: index, citation: source));
        } else {
          kept.add(source);
        }
      }
      _put(note.copyWith(sources: kept), hlc, notBefore: notBefore);
    }
    return removed;
  }

  /// Takes the book [bookId] out of every project. Call it inside
  /// [LibraryDatabase.write], wherever a book is deleted.
  void dropBookWithin(String bookId, String hlc) {
    for (final row in _db.select(
      'SELECT DISTINCT src_id FROM edges WHERE dst_id = ?',
      [bookId],
    )) {
      final note = byId(row['src_id'] as String)!;
      _put(
        note.copyWith(
          links: [
            for (final link in note.links)
              if (link.to != bookId) link,
          ],
        ),
        hlc,
      );
    }
  }

  /// Puts back what [unciteWithin] took out. Call it inside
  /// [LibraryDatabase.write].
  void reciteWithin(Iterable<RemovedCitation> removed, String hlc) {
    for (final (:zettelId, :index, :citation) in removed) {
      final note = byId(zettelId);
      if (note == null) continue;
      if (note.sources.any((s) => s.annotationId == citation.annotationId)) {
        continue;
      }
      final sources = [...note.sources];
      sources.insert(index.clamp(0, sources.length), citation);
      _put(note.copyWith(sources: sources), hlc);
    }
  }

  /// Whether nothing holds the note [id] any more: it was made from a
  /// highlight, the user never changed it, and it is linked to nothing.
  bool isLeftOver(String id) {
    final note = byId(id);
    return note != null &&
        note.isAutoCreated &&
        note.sources.isEmpty &&
        note.links.isEmpty &&
        linkingTo(id).isEmpty;
  }

  /// Makes all edges again from what the notes hold.
  void rebuildEdges() => _database.write((_) {
    _db.execute('DELETE FROM edges');
    for (final row in _db.select('SELECT * FROM zettels')) {
      _putEdges(_fromRow(row));
    }
  });

  void _put(Zettel it, String hlc, {DateTime? notBefore}) {
    _db.execute(
      'INSERT INTO zettels (id, title, body_md, tags_json, sources_json, '
      'links_json, auto_created, needs_review, extra_json, created_at, '
      'updated_hlc) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT (id) DO UPDATE SET title = excluded.title, '
      'body_md = excluded.body_md, tags_json = excluded.tags_json, '
      'sources_json = excluded.sources_json, '
      'links_json = excluded.links_json, '
      'auto_created = excluded.auto_created, '
      'needs_review = excluded.needs_review, '
      'extra_json = excluded.extra_json, updated_hlc = excluded.updated_hlc',
      [
        it.id,
        it.title,
        it.body,
        jsonEncode(it.tags),
        jsonEncode([for (final source in it.sources) source.json]),
        jsonEncode([for (final link in it.links) link.json]),
        it.isAutoCreated ? 1 : 0,
        it.needsReview ? 1 : 0,
        it.extraJson,
        it.createdAt,
        hlc,
      ],
    );
    _db.execute('DELETE FROM edges WHERE src_id = ?', [it.id]);
    _putEdges(it);
    _database
      ..index(
        entityType: 'zettel',
        entityId: it.id,
        bookId: null,
        title: it.title,
        // Without the ids, which nobody searches for.
        body: [withoutLinks(it.body), ...it.tags].join('\n'),
      )
      ..queueUpload(_path(it.id), hlc, notBefore: notBefore);
  }

  /// The only place that makes edges, from nothing but the note itself.
  void _putEdges(Zettel it) {
    final edges = [
      for (final source in it.sources) (source.annotationId, 'cites'),
      for (final link in it.links) (link.to, link.relation.key),
    ];
    for (final (to, relation) in edges) {
      if (to == null) continue;
      _db.execute(
        'INSERT OR IGNORE INTO edges (src_id, dst_id, relation) '
        'VALUES (?, ?, ?)',
        [it.id, to, relation],
      );
    }
  }

  static String _path(String id) => 'zettels/$id.json';

  static Zettel _fromRow(Row row) => Zettel(
    id: row['id'] as String,
    title: row['title'] as String,
    body: row['body_md'] as String,
    tags: _tagsOf(row),
    sources: [
      for (final json in mapsIn(row['sources_json'] as String)) Citation(json),
    ],
    links: [
      for (final json in mapsIn(row['links_json'] as String)) NoteLink(json),
    ],
    isAutoCreated: row['auto_created'] == 1,
    needsReview: row['needs_review'] == 1,
    extraJson: row['extra_json'] as String?,
    createdAt: row['created_at'] as String,
  );
}
