import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/annotation_repository.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/book_repository.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/zettel.dart';
import 'package:scholion/data/zettel_repository.dart';
import 'package:scholion/features/annotations/annotations_controller.dart';

void main() {
  late LibraryDatabase database;
  late ZettelRepository notes;
  late AnnotationsController marks;

  setUp(() async {
    database = await LibraryDatabase.open(null);
    BookRepository(database).add(
      const Book(
        id: 'bk_1',
        title: 'The Essays',
        authors: ['Francis Bacon'],
        year: null,
        format: BookFormat.pdf,
      ),
      sha256: 'x',
      localPath: 'file',
    );
    notes = ZettelRepository(database);
    marks = AnnotationsController(AnnotationRepository(database), 'bk_1');
    database.db.execute('DELETE FROM sync_outbox');
  });
  tearDown(() => database.close());

  List<List<Object?>> rows(String sql) => database.db.select(sql).rows;
  List<List<Object?>> outbox() => rows(
    'SELECT op_type, logical_path, not_before IS NOT NULL FROM sync_outbox '
    'ORDER BY seq',
  );
  List<List<Object?>> edges() =>
      rows('SELECT * FROM edges ORDER BY src_id, dst_id, relation');

  Annotation mark(String text) => marks.highlight([
    (
      text: text,
      anchor: const PdfAnchor(
        pageIndex: 203,
        rects: [Rect.fromLTWH(0.1, 0.1, 0.5, 0.02)],
      ),
    ),
  ], HighlightColor.ochre).single;

  Citation cite(Annotation mark) =>
      Citation.of(annotationId: mark.id, bookId: mark.bookId);

  test('has the form of the spec', () {
    final other = notes.add(title: 'Attention');
    final highlight = mark('Read not to contradict');
    final note = notes.add(
      title: 'One idea',
      body: 'See [[${other.id}|Attention]].',
      source: cite(highlight),
    );
    expect(note.id, matches(r'^z_[0-9A-HJKMNP-TV-Z]{26}$'));
    expect(note.createdAt, matches(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$'));
    final row = database.db.select(
      'SELECT sources_json, links_json FROM zettels WHERE id = ?',
      [note.id],
    ).single;
    expect(jsonDecode(row['sources_json'] as String), [
      {'annotation_id': highlight.id, 'book_id': 'bk_1'},
    ]);
    expect(jsonDecode(row['links_json'] as String), [
      {'to': other.id, 'relation': 'related'},
    ]);
    final passage = notes.cited(note.id).single;
    expect((passage.bookTitle, passage.page), ('The Essays', 204));
  });

  test('writing updates the row, the search and the outbox', () {
    final note = notes.add(title: 'Epoché', body: 'Suspend the verdict');
    database.db.execute('DELETE FROM sync_outbox');
    notes.edit(note.id, body: 'Set judgment aside');
    expect(outbox(), [
      ['put', 'zettels/${note.id}.json', 0],
    ]);
    expect(notes.search('verdict'), isEmpty);
    expect(notes.search('epoche judg')!.single.id, note.id);
    expect(notes.search(' ?! '), isNull);
  });

  test('finds notes by title first, then by text, then by what they cite', () {
    final quoting = notes.add(
      title: 'Bacon',
      source: cite(mark('Reading maketh a full man')),
    );
    final inText = notes.add(title: 'Husserl', body: 'On reading slowly');
    final inTitle = notes.add(title: 'Reading without a verdict');
    expect(notes.search('reading')!.map((it) => it.id), [
      inTitle.id,
      inText.id,
      quoting.id,
    ]);
    // An id in a link is not a word of the note.
    notes.edit(inText.id, body: '[[${quoting.id}|Bacon]]');
    expect(notes.search(quoting.id), isEmpty);
  });

  test('links follow the text and keep their relation', () {
    final a = notes.add(title: 'A');
    final b = notes.add(title: 'B');
    final c = notes.add(title: 'C', body: '[[${a.id}|A]] [[${b.id}|B]]');
    notes.relate(c.id, a.id, LinkRelation.contradicts);
    notes.edit(c.id, body: 'Only [[${a.id}|A]] and itself [[${c.id}|C]]');
    expect(notes.linkedFrom(c.id), [
      (id: a.id, title: 'A', relation: LinkRelation.contradicts),
    ]);
    expect(notes.linkingTo(a.id).single.id, c.id);
    expect(notes.linkingTo(b.id), isEmpty);
    // Renaming needs no change to the notes that link here.
    database.db.execute('DELETE FROM sync_outbox');
    notes.edit(a.id, title: 'Attention');
    expect(notes.linkedFrom(c.id).single.title, 'Attention');
    expect(outbox(), hasLength(1));
  });

  test('a link without a mention, and what a newer version adds, stay', () {
    final a = notes.add(title: 'A');
    final b = notes.add(title: 'B');
    final links = [
      {'to': a.id, 'relation': 'refutes', 'since': 4},
    ];
    database.db.execute(
      "UPDATE zettels SET links_json = ?, extra_json = '{\"x\":1}', "
      "tags_json = '[\"t\"]' WHERE id = ?",
      [jsonEncode(links), b.id],
    );
    notes
      ..rebuildEdges()
      ..edit(b.id, body: 'More');
    expect(notes.linkedFrom(b.id).single.relation, LinkRelation.related);
    expect(
      rows(
        "SELECT links_json, extra_json, tags_json FROM zettels "
        "WHERE title = 'B'",
      ),
      [
        [jsonEncode(links), '{"x":1}', '["t"]'],
      ],
    );
  });

  test('rebuilding the edges gives the same as normal use', () {
    final cited = mark('one');
    final gone = mark('two');
    final a = notes.add(title: 'A', source: cite(cited));
    final b = notes.add(title: 'B', body: '[[${a.id}|A]]', source: cite(gone));
    final c = notes.add(title: 'C', body: '[[${a.id}|A]] [[${b.id}|B]]');
    notes
      ..relate(c.id, b.id, LinkRelation.exampleOf)
      ..cite(c.id, cite(cited))
      ..edit(a.id, body: '[[${c.id}|C]]')
      ..edit(c.id, body: '[[${b.id}|B]]');
    marks.delete(gone.id);
    notes.delete(notes.add(title: 'D', body: '[[${a.id}|A]]').id);
    // A link to a note that is gone, or has not arrived yet, is kept.
    notes.delete(a.id);
    final before = edges();
    expect(before, hasLength(3));
    notes.rebuildEdges();
    expect(edges(), before);
  });

  test('a project holds books as links, which notes and graph leave out', () {
    final project = notes.add(
      title: 'An essay',
      tags: const ['Project'],
      books: const ['bk_1'],
    );
    notes.add(title: 'Other', tags: const ['projector']);
    expect(
      rows('SELECT links_json FROM zettels WHERE id = \'${project.id}\''),
      [
        ['[{"to":"bk_1","relation":"related"}]'],
      ],
    );
    expect(notes.projects().single.books, ['bk_1']);
    expect(notes.linkedFrom(project.id), isEmpty);
    expect(notes.ideas().linksFrom(project.id), isEmpty);
    // Writing on its page keeps them, and so does making the edges again.
    notes
      ..edit(project.id, body: 'A plan.')
      ..rebuildEdges();
    expect(edges(), [
      [project.id, 'bk_1', 'related'],
    ]);

    database.db.execute('DELETE FROM sync_outbox');
    BookRepository(database).delete('bk_1');
    expect(notes.byId(project.id)!.books, isEmpty);
    expect(edges(), isEmpty);
    expect(
      outbox().map((row) => row[1]),
      contains('zettels/${project.id}.json'),
    );
  });

  test('deleting a cited highlight keeps the note, without the citation', () {
    final first = mark('one');
    final second = mark('two');
    final note = notes.add(title: 'Both', source: cite(first));
    notes.cite(note.id, cite(second));
    database.db.execute('DELETE FROM sync_outbox');
    marks.delete(first.id);
    expect(notes.byId(note.id)!.sources.single.annotationId, second.id);
    expect(notes.cited(note.id).single.text, 'two');
    expect(outbox(), [
      // It waits, like the deletion itself.
      ['put', 'zettels/${note.id}.json', 1],
      ['put', 'tombstones/${database.deviceId}.json', 1],
      ['delete', 'annotations/bk_1/${first.id}.json', 1],
    ]);

    // Undone, it stands where it stood.
    marks.undo();
    expect(notes.cited(note.id).map((it) => it.text), ['one', 'two']);
    marks.redo();
    expect(notes.cited(note.id).map((it) => it.text), ['two']);
    marks.undo();
    expect(notes.cited(note.id).map((it) => it.text), ['one', 'two']);
  });

  test('only a note nobody touched is left over', () {
    final highlight = mark('one');
    final untouched = notes.add(
      title: 'one',
      source: cite(highlight),
      isAutoCreated: true,
    );
    final edited = notes.add(
      title: 'one',
      source: cite(highlight),
      isAutoCreated: true,
    );
    notes.edit(edited.id, body: 'Mine');
    final linked = notes.add(
      title: 'one',
      source: cite(highlight),
      isAutoCreated: true,
    );
    notes.edit(edited.id, body: '[[${linked.id}|one]]');
    marks.delete(highlight.id);
    expect(marks.lastUncited, {untouched.id, edited.id, linked.id});
    expect(marks.lastUncited.where(notes.isLeftOver), [untouched.id]);

    // Deleted along with its highlight, it also comes back with it.
    marks
      ..addToLastStep([notes.delete(untouched.id)!])
      ..undo();
    expect(notes.cited(untouched.id).single.text, 'one');
    expect(rows('SELECT * FROM tombstones'), isEmpty);
  });

  test('a deleted note leaves a tombstone, and can come back', () {
    final a = notes.add(title: 'A', body: 'verdict');
    final b = notes.add(title: 'B', body: 'See [[${a.id}|A]]');
    database.db.execute('DELETE FROM sync_outbox');
    final gone = notes.delete(a.id)!;
    expect(notes.search('verdict'), isEmpty);
    expect(notes.linkedFrom(b.id), isEmpty);
    expect(outbox(), [
      ['put', 'tombstones/${database.deviceId}.json', 1],
      ['delete', 'zettels/${a.id}.json', 1],
    ]);
    expect(rows('SELECT id, kind, book_id FROM tombstones'), [
      [a.id, 'zettel', null],
    ]);
    expect(notes.edit(a.id, body: 'too late'), isNull);
    notes.restore(gone);
    expect(notes.linkedFrom(b.id).single.title, 'A');
    expect(rows('SELECT * FROM tombstones'), isEmpty);
    expect(outbox().map((row) => row[0]), everyElement('put'));
  });
}
