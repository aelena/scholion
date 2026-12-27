import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/annotation_repository.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/book_repository.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/features/annotations/annotations_controller.dart';

Passage _passage(String text, {int page = 0, int at = 0}) => (
  text: text,
  anchor: PdfAnchor(
    pageIndex: page,
    charStart: at,
    charEnd: at + text.length,
    rects: const [Rect.fromLTWH(0.142, 0.311, 0.715, 0.024)],
    prefix: 'before ',
    suffix: ' after',
  ),
);

void main() {
  late LibraryDatabase database;
  late BookRepository books;
  late AnnotationsController marks;

  AnnotationsController open() =>
      AnnotationsController(AnnotationRepository(database), 'bk_1');

  setUp(() async {
    database = await LibraryDatabase.open(null);
    books = BookRepository(database)
      ..add(
        const Book(
          id: 'bk_1',
          title: 'Ethica',
          authors: ['Spinoza'],
          year: null,
          format: BookFormat.pdf,
        ),
        sha256: 'x',
        localPath: 'file',
      );
    database.db.execute('DELETE FROM sync_outbox');
    marks = open();
  });
  tearDown(() => database.close());

  List<List<Object?>> rows(String sql) => database.db.select(sql).rows;
  List<List<Object?>> outbox() => rows(
    'SELECT op_type, logical_path, not_before IS NOT NULL FROM sync_outbox '
    'ORDER BY seq',
  );

  test('the anchor has the form of the spec', () {
    final mark = marks.highlight([
      _passage('Deus', page: 41, at: 318),
    ], HighlightColor.ochre).single;
    expect(jsonDecode(mark.anchorJson), {
      'type': 'pdf',
      'page_index': 41,
      'char_start': 318,
      'char_end': 322,
      'rects': [
        {'x': 0.142, 'y': 0.311, 'w': 0.715, 'h': 0.024},
      ],
      'quote': {'prefix': 'before ', 'suffix': ' after'},
    });
    expect(mark.id, matches(r'^ann_[0-9A-HJKMNP-TV-Z]{26}$'));
    expect(mark.createdAt, matches(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$'));
  });

  test('ids sort by time', () {
    final early = newUlid(DateTime.utc(2026, 12, 27));
    final late = newUlid(DateTime.utc(2026, 12, 27, 0, 0, 0, 1));
    expect(late.compareTo(early), greaterThan(0));
    // The value the ULID specification gives for its example time.
    expect(
      newUlid(DateTime.fromMillisecondsSinceEpoch(1469918176385)),
      startsWith('01ARYZ6S41'),
    );
  });

  test('writing updates the row, the search and the outbox', () {
    final id = marks
        .highlight([_passage('Deus sive Natura')], HighlightColor.ochre)
        .single
        .id;
    marks.setNote(id, 'Compare with Bruno');
    expect(books.search('natura bruno'), {'bk_1'});
    expect(outbox(), [
      ['put', 'annotations/bk_1/$id.json', 0],
    ]);
    final book = books.byId('bk_1')!;
    expect((book.highlightCount, book.noteCount), (1, 1));
    expect(book.recentMarks.single.text, 'Deus sive Natura');
    expect(book.recentMarks.single.place, 'p. 1');
    expect(open().all.single.note, 'Compare with Bruno');
  });

  test('deleting leaves a tombstone that waits before the file goes', () {
    final id = marks
        .highlight([_passage('Deus')], HighlightColor.ochre)
        .single
        .id;
    marks.delete(id);
    expect(books.search('deus'), isEmpty);
    expect(rows('SELECT count(*) FROM annotations'), [
      [0],
    ]);
    expect(outbox(), [
      ['put', 'tombstones/${database.deviceId}.json', 1],
      ['delete', 'annotations/bk_1/$id.json', 1],
    ]);
    expect(rows('SELECT id, kind, book_id FROM tombstones'), [
      [id, 'annotation', 'bk_1'],
    ]);

    // Undone, nothing is left of the deletion, and the edit is newer than it.
    marks.undo();
    expect(books.search('deus'), {'bk_1'});
    expect(rows('SELECT id FROM tombstones'), isEmpty);
    expect(outbox().map((row) => row[0]), everyElement('put'));
  });

  test('undo brings back what this version does not know', () {
    final id = marks
        .highlight([_passage('Deus')], HighlightColor.ochre)
        .single
        .id;
    const odd = '{"type":"pdf","page_index":2,"rects":[],"new":1}';
    database.db.execute(
      "UPDATE annotations SET color = 'plum', extra_json = '{\"a\":1}', "
      "llm_enrichment_json = '{}', needs_review = 1, anchor_json = ?",
      [odd],
    );
    marks = open()
      ..delete(id)
      ..undo();
    expect(
      rows(
        'SELECT color, extra_json, llm_enrichment_json, needs_review, '
        'anchor_json FROM annotations',
      ),
      [
        ['plum', '{"a":1}', '{}', 1, odd],
      ],
    );
  });

  test('a failed write changes nothing and says so', () {
    marks.highlight([_passage('one')], HighlightColor.ochre);
    database.db.execute('DROP TABLE sync_outbox');
    expect(marks.highlight([_passage('two')], HighlightColor.ochre), isEmpty);
    expect(marks.hasFailed, isTrue);
    expect(marks.all.single.text, 'one');
    expect(rows('SELECT text FROM annotations'), [
      ['one'],
    ]);
  });

  test('a new change ends what could be redone', () {
    marks
      ..highlight([_passage('one')], HighlightColor.ochre)
      ..undo()
      ..highlight([_passage('two')], HighlightColor.ochre);
    expect(marks.canRedo, isFalse);
    expect(marks.redo(), isEmpty);
    expect(marks.all.single.text, 'two');
  });

  test('stands in the order of the book, the unplaced last', () {
    marks
      ..highlight([_passage('d', page: 3)], HighlightColor.ochre)
      ..highlight([_passage('b', page: 1, at: 90)], HighlightColor.ochre)
      ..highlight([_passage('a', page: 1, at: 5)], HighlightColor.ochre);
    database.db.execute(
      "UPDATE annotations SET anchor_json = '{\"type\":\"epub\"}' "
      "WHERE text = 'a'",
    );
    expect(open().all.map((it) => it.text), ['b', 'd', 'a']);
  });

  test('nothing is written once the library closes', () {
    marks.close();
    expect(marks.highlight([_passage('x')], HighlightColor.rose), isEmpty);
  });
}
