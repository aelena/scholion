import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/deep_link.dart';
import 'package:scholion/data/formats/book_inspection.dart';
import 'package:scholion/data/formats/zip_reader.dart';
import 'package:scholion/data/zettel.dart';
import 'package:scholion/data/zettel_repository.dart';
import 'package:scholion/features/export/linked_notes_export.dart';

const _a = 'z_01JG3QK5B1C3D4EFGHJKMNPQRS';
const _b = 'z_01JG3QK6C2D4E5FGHJKMNPQRST';
const _book = 'bk_t6dnbamijr6wlgrp5kqmkwwqcw';
const _mark = 'ann_01JG3QK4X8M2N7PABCDEFGHJKM';

NoteToExport _note(
  String id,
  String title, {
  String body = '',
  List<NoteLink> links = const [],
  List<String> tags = const [],
  List<CitedPassage> cited = const [],
}) => (
  note: Zettel(
    id: id,
    title: title,
    body: body,
    links: links,
    tags: tags,
    createdAt: '2026-12-27T08:54:00Z',
  ),
  cited: cited,
);

void main() {
  final files = linkedNotesAsFiles([
    _note(
      _a,
      'Reading: "without" a verdict',
      body: 'See [[$_b|Old]], [[$_b|Old|this]] and [[Not yet]].',
      links: [NoteLink.of(_b, LinkRelation.exampleOf)],
      tags: const ['theme', 'a: b'],
      cited: const [
        CitedPassage(
          annotationId: _mark,
          bookId: _book,
          text: 'Read not to *contradict*',
          note: 'Weigh it, see https://example.org',
          bookTitle: 'The Essays',
          authors: ['Francis Bacon'],
          page: 204,
        ),
      ],
    ),
    _note(_b, 'Attention (is a choice)'),
  ]);

  test('a note becomes Markdown with front matter', () {
    expect(files.first.name, 'Reading without a verdict.md');
    expect(files.first.text, '''
---
id: $_a
title: "Reading: \\"without\\" a verdict"
created: 2026-12-27T08:54:00Z
tags:
  - "theme"
  - "a: b"
sources:
  - "scholion://open?book=$_book&ann=$_mark"
---

# Reading: "without" a verdict

See [Attention (is a choice)](Attention%20%28is%20a%20choice%29.md), [this](Attention%20%28is%20a%20choice%29.md) and [[Not yet]].

## From the margin

> Read not to \\*contradict\\*
>
> [Francis Bacon, The Essays, p. 204](scholion://open?book=$_book&ann=$_mark)

Weigh it, see https://example.org

## Linked notes

- example of: [Attention (is a choice)](Attention%20%28is%20a%20choice%29.md)
''');
  });

  test('every link between files leads to a file', () {
    final names = {for (final file in files) file.name};
    final targets = [
      for (final file in files)
        for (final link in RegExp(r'\]\(([^()]*\.md)\)').allMatches(file.text))
          Uri.decodeComponent(link[1]!),
    ];
    expect(targets, hasLength(3));
    expect(targets.toSet().difference(names), isEmpty);
  });

  test('names are safe and never the same', () {
    final names = linkedNotesAsFiles([
      _note('1', 'Same'),
      _note('2', 'same'),
      _note('3', ''),
      _note('4', 'con'),
      _note('5', 'What? #1/2.'),
      _note('6', 'Épojé 😀'),
    ]).map((file) => file.name);
    expect(names, [
      'Same.md',
      'same 2.md',
      'Untitled.md',
      'Note con.md',
      'What 1 2.md',
      'Épojé 😀.md',
    ]);
  });

  test('a second export leaves the first alone', () async {
    final parent = Directory.systemTemp.createTempSync('scholion');
    addTearDown(() => parent.deleteSync(recursive: true));
    final first = await writeToNewFolder(parent, 'Notes', files);
    final second = await writeToNewFolder(parent, 'Notes', files);
    expect(second.path, isNot(first.path));
    expect(first.listSync(), hasLength(2));
  });

  test('the archive can be read again', () async {
    final folder = Directory.systemTemp.createTempSync('scholion');
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = File('${folder.path}/notes.zip')
      ..writeAsBytesSync(
        zipOf([...files, (name: 'Épojé.md', text: 'judgement: ἐποχή')]),
      );
    final opened = file.openSync();
    addTearDown(opened.closeSync);
    final zip = ZipReader(FileBytes(opened));
    expect(utf8.decode(zip.read('Épojé.md')!), 'judgement: ἐποχή');
    expect(utf8.decode(zip.read(files.first.name)!), files.first.text);
    // Another program checks the sums, which the app does not read.
    if (Platform.isLinux) {
      final result = Process.runSync('unzip', ['-t', file.path]);
      expect(result.exitCode, 0, reason: '${result.stdout}');
    }
  });

  group('a deep link', () {
    test('survives being written and read', () {
      const link = DeepLink(bookId: _book, annotationId: _mark);
      final read = DeepLink.tryParse(Uri.parse('$link'))!;
      expect((read.bookId, read.annotationId), (_book, _mark));
    });

    test('can name a page, or words to find', () {
      const page = DeepLink(bookId: _book, page: 12);
      expect(DeepLink.tryParse(Uri.parse('$page'))!.page, 12);
      const words = 'qué & cómo: 100% «así» + b=c';
      const link = DeepLink(bookId: _book, words: words);
      expect(DeepLink.tryParse(Uri.parse('$link'))!.words, words);
      for (final odd in [
        'page=0',
        'page=-1',
        'page=1e9',
        'page=99999999999999999999',
        'find=%20%0A',
        'find=${'a' * 201}',
      ]) {
        final read = DeepLink.tryParse(
          Uri.parse('scholion://open?book=$_book&$odd'),
        )!;
        expect((read.page, read.words), (null, null), reason: odd);
      }
    });

    test('can say where the book is, on this computer only', () {
      for (final file in [r'C:\Libros\Ética & más\a+b 100%.epub', '/b/a.PDF']) {
        final link = DeepLink(bookId: _book, file: file);
        expect(DeepLink.tryParse(Uri.parse('$link'))!.file, file);
      }
      for (final odd in [
        r'\\server\share\a.pdf',
        '//server/share/a.pdf',
        r'/\server\share\a.pdf',
        r'\\?\C:\a.pdf',
        'file:///b/a.pdf',
        '../a.pdf',
        'a.pdf',
        '/b/a.exe',
        '/b/a\n.pdf',
      ]) {
        final link = DeepLink(bookId: _book, file: odd);
        expect(
          DeepLink.tryParse(Uri.parse('$link'))!.file,
          isNull,
          reason: odd,
        );
      }
    });

    test('is refused when it is anything else', () {
      for (final link in [
        'scholion://open',
        'scholion://delete?book=$_book',
        'https://open?book=$_book',
        'scholion://open?book=../../x',
        'scholion://open?book=%FF',
      ]) {
        expect(DeepLink.tryParse(Uri.parse(link)), isNull, reason: link);
      }
      final odd = DeepLink.tryParse(
        Uri.parse("scholion://open?book=$_book&ann=' OR 1"),
      );
      expect(odd!.annotationId, isNull);
    });
  });

  test('a project lists its books, without those not known here', () {
    final text = linkedNotesAsFiles(
      [
        _note(
          _a,
          'An essay',
          links: [
            NoteLink.of(_book, LinkRelation.related),
            NoteLink.of('bk_gone', LinkRelation.related),
          ],
        ),
      ],
      bookLabel: (id) => id == _book ? 'Francis Bacon, The Essays' : null,
    ).single.text;
    expect(
      text,
      endsWith(
        '## Books\n\n'
        '- [Francis Bacon, The Essays](scholion://open?book=$_book)\n',
      ),
    );
  });
}
