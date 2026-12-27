import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/ink.dart';
import 'package:scholion/data/note_text.dart';
import 'package:scholion/data/zettel.dart';
import 'package:scholion/features/export/markdown_export.dart';

Book _book(String title) => Book(
  id: 'bk_1',
  title: title,
  authors: const ['Francis Bacon', 'A. *Editor*'],
  year: 1625,
  format: BookFormat.pdf,
);

Annotation _highlight(int page, double top, String text, [String? note]) =>
    Annotation.highlight(
      bookId: 'bk_1',
      passage: (
        text: text,
        anchor: PdfAnchor(
          pageIndex: page,
          rects: [Rect.fromLTWH(0.1, top, 0.5, 0.02)],
        ),
      ),
      color: HighlightColor.sage,
      now: DateTime.utc(2026),
    ).withNote(note);

void main() {
  test('follows the pages and keeps notes as they were written', () {
    final text = notesAsMarkdown(_book('The Essays'), [
      _highlight(6, 0.5, 'Some books are to be tasted'),
      _highlight(1, 0.2, '1. A [link](x) & #tag', 'See **this**\n\n- and that'),
      _highlight(6, 0.1, '# Crafty men'),
      Annotation.ink(
        bookId: 'bk_1',
        pageIndex: 6,
        strokes: const [
          InkStroke(points: [(x: 0.5, y: 0.3, pressure: 0.3, millis: 0)]),
        ],
        now: DateTime.utc(2026),
      ),
      const Annotation(
        id: 'ann_1',
        bookId: 'bk_1',
        kind: AnnotationKind.highlight,
        anchorJson: '{}',
        text: 'Lost',
        createdAt: '',
      ),
    ]);
    expect(text, r'''
# The Essays

Francis Bacon, A. \*Editor\*, 1625

## Page 2

> 1\. A \[link\](x) & #tag

See **this**

- and that

## Page 7

> \# Crafty men

*Written with the pen. The PDF export shows it.*

> Some books are to be tasted

## Without a page

> Lost
''');
  });

  test('the linked notes that cite the book come last', () {
    final mark = _highlight(1, 0.2, 'Weigh and consider');
    const other = 'z_01ARZ3NDEKTSV4RRFFQ69G5FAV';
    final text = notesAsMarkdown(
      _book('The Essays'),
      [mark],
      citing: [
        (
          note: const Zettel(
            id: 'z_1',
            title: 'On *judgment*',
            body: 'Against [[$other|Old name]], **wait**.',
            createdAt: '',
          ),
          cites: [mark.id],
        ),
      ],
      titleOf: (id) => id == other ? 'Haste' : null,
    );
    expect(
      text,
      endsWith(
        '> Weigh and consider\n\n## Linked notes\n\n'
        '### On \\*judgment\\*\n\nAgainst Haste, **wait**.\n',
      ),
    );
  });

  test('the marks of an e-book follow its words, without pages', () {
    Annotation mark(String cfi, String text) => Annotation.highlight(
      bookId: 'bk_1',
      passage: (text: text, anchor: EpubAnchor(cfi: cfi)),
      color: HighlightColor.sage,
      now: DateTime.utc(2026),
    );
    final text = notesAsMarkdown(_book('The Essays'), [
      mark('epubcfi(/6/10!/4/2,/1:0,/1:9)', 'Last'),
      mark('epubcfi(/6/4!/4/2,/1:0,/1:9)', 'First').withNote('Mine'),
    ]);
    expect(text, endsWith('1625\n\n> First\n\nMine\n\n> Last\n'));
  });

  test('file names suit every system', () {
    for (final (title, name) in [
      ('The Essays', 'The Essays'),
      (r'a/b\c: "d"?', 'a b c d'),
      ('...', untitled),
      ('CON', 'Note CON'),
      ('Who? Me.', 'Who Me'),
      ('x' * 300, 'x' * 80),
      ('本' * 90, '本' * 80),
    ]) {
      expect(fileNameOf(_book(title), 'md'), '$name.md');
    }
    expect(
      fileNameOf(_book('Ethica'), 'pdf', suffix: ' (annotated)'),
      'Ethica (annotated).pdf',
    );
  });
}
