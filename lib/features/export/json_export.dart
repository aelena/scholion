import 'dart:convert';

import '../../data/annotation.dart';
import '../../data/book.dart';
import '../../data/deep_link.dart';
import '../../data/ink.dart';
import 'markdown_export.dart';

/// Everything marked in [book], and the linked notes that cite it, for other
/// programs. The form is described in docs/decisions/json-export.md.
String notesAsJson(
  Book book,
  List<Annotation> marks, {
  List<CitingNote> citing = const [],
  required DateTime now,
}) {
  final (:placed, :unplaced) = inOrderOfPlace(marks);
  return const JsonEncoder.withIndent('  ').convert({
    'format': 'scholion-book-notes',
    'version': 1,
    'exported_at': '${now.toUtc().toIso8601String().substring(0, 19)}Z',
    'book': {
      'id': book.id,
      'title': book.title,
      'authors': book.authors,
      'year': book.year,
      'series': book.series,
      'format': book.format.name,
      'tags': book.tags,
      'topics': book.topics,
      'link': '${DeepLink(bookId: book.id)}',
    },
    'annotations': [
      for (final mark in placed.followedBy(unplaced))
        {
          'id': mark.id,
          'kind': mark.kind.name,
          'color': mark.colorName,
          'page': switch (mark.anchor) {
            PdfAnchor(:final pageIndex) => pageIndex + 1,
            _ => null,
          },
          'text': mark.text,
          'note': mark.note,
          'created_at': mark.createdAt,
          'link': '${DeepLink(bookId: book.id, annotationId: mark.id)}',
          'anchor': _json(mark.anchorJson),
          if (mark.ink case final ink?)
            'strokes': [
              for (final stroke in decodeInk(ink) ?? const <InkStroke>[])
                stroke.toJson(),
            ],
        },
    ],
    'linked_notes': [
      for (final (:note, :cites) in citing)
        {
          'id': note.id,
          'title': note.title,
          'body': note.body,
          'tags': note.tags,
          'created_at': note.createdAt,
          'cites': cites,
        },
    ],
  });
}

/// An anchor of a newer version goes along as it is.
Object? _json(String text) {
  try {
    return jsonDecode(text);
  } on FormatException {
    return null;
  }
}
