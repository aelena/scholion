import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/ink.dart';
import 'package:scholion/data/zettel.dart';
import 'package:scholion/features/export/json_export.dart';

void main() {
  final now = DateTime.utc(2026, 12, 27, 20);

  Map<String, Object?> export(
    BookFormat format,
    List<Annotation> marks, [
    List<Zettel> notes = const [],
  ]) => jsonDecode(
    notesAsJson(
      Book(
        id: 'bk_1',
        title: 'The Essays',
        authors: const ['Francis Bacon'],
        year: 1625,
        format: format,
      ),
      marks,
      citing: [
        for (final note in notes) (note: note, cites: [marks.first.id]),
      ],
      now: now,
    ),
  ) as Map<String, Object?>;

  test('has every detail of what is marked in a PDF', () {
    final highlight = Annotation.highlight(
      bookId: 'bk_1',
      passage: (
        text: 'to be “tasted”',
        anchor: const PdfAnchor(
          pageIndex: 6,
          rects: [Rect.fromLTWH(0.1, 0.2, 0.5, 0.02)],
        ),
      ),
      color: HighlightColor.sage,
      now: now,
    ).withNote('See **this**\nand that');
    final ink = Annotation.ink(
      bookId: 'bk_1',
      pageIndex: 1,
      strokes: const [
        InkStroke(
          points: [(x: 0.5, y: 0.3, pressure: 0.3, millis: 0)],
          color: 'rose',
          width: 0.005,
        ),
      ],
      now: now,
    );
    final all = export(
      BookFormat.pdf,
      [highlight, ink],
      const [
        Zettel(
          id: 'z_1',
          title: 'On judgment',
          body: 'Wait.',
          tags: ['theme'],
          createdAt: '2026-12-27T19:00:00Z',
        ),
      ],
    );
    expect(all['format'], 'scholion-book-notes');
    expect(all['version'], 1);
    expect(all['exported_at'], '2026-12-27T20:00:00Z');
    expect(all['book'], containsPair('title', 'The Essays'));
    final [first, second] = all['annotations']! as List;
    expect(first, containsPair('kind', 'ink'));
    expect(first, containsPair('page', 2));
    expect(((first as Map)['strokes'] as List).single, {
      'tool': 'pen',
      'color': 'rose',
      'width': 0.005,
      'points': [
        [0.5, 0.3, 0.3, 0],
      ],
    });
    expect(second, {
      'id': highlight.id,
      'kind': 'highlight',
      'color': 'sage',
      'page': 7,
      'text': 'to be “tasted”',
      'note': 'See **this**\nand that',
      'created_at': '2026-12-27T20:00:00Z',
      'link': 'scholion://open?book=bk_1&ann=${highlight.id}',
      'anchor': jsonDecode(highlight.anchorJson),
    });
    expect(all['linked_notes'], [
      {
        'id': 'z_1',
        'title': 'On judgment',
        'body': 'Wait.',
        'tags': ['theme'],
        'created_at': '2026-12-27T19:00:00Z',
        'cites': [highlight.id],
      },
    ]);
  });

  test('an e-book has places instead of pages', () {
    final mark = Annotation.highlight(
      bookId: 'bk_1',
      passage: (
        text: 'Read not to contradict',
        anchor: const EpubAnchor(cfi: 'epubcfi(/6/4!/4/2,/1:0,/1:9)'),
      ),
      color: HighlightColor.ochre,
      now: now,
    );
    const unreadable = Annotation(
      id: 'ann_1',
      bookId: 'bk_1',
      kind: AnnotationKind.highlight,
      anchorJson: '{',
      text: 'Lost',
      createdAt: '',
    );
    final marks =
        export(BookFormat.epub, [unreadable, mark])['annotations']! as List;
    expect(marks.first, containsPair('page', null));
    expect(
      (marks.first as Map)['anchor'],
      containsPair('cfi', 'epubcfi(/6/4!/4/2,/1:0,/1:9)'),
    );
    expect(marks.last, containsPair('text', 'Lost'));
    expect(marks.last, containsPair('anchor', null));
  });
}
