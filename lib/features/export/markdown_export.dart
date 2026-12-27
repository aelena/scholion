import '../../data/annotation.dart';
import '../../data/book.dart';
import '../../data/note_text.dart';
import '../../data/zettel.dart';
import 'linked_notes_export.dart';

/// A linked note, and the marks of the book that it cites.
typedef CitingNote = ({Zettel note, List<String> cites});

/// The marks in the order of the book, and those whose place is not known.
({List<Annotation> placed, List<Annotation> unplaced}) inOrderOfPlace(
  List<Annotation> marks,
) => (
  placed: [
    for (final mark in marks)
      if (mark.anchor != null) mark,
  ]..sort(_byPlace),
  unplaced: [
    for (final mark in marks)
      if (mark.anchor == null) mark,
  ],
);

/// Everything marked in [book] as Markdown, in the order of its pages, then the
/// linked notes that cite it. Links in those become the words they show.
///
/// The marks of an e-book stand in the order of its words, without pages: only
/// the open book can count them.
String notesAsMarkdown(
  Book book,
  List<Annotation> marks, {
  List<CitingNote> citing = const [],
  String? Function(String id)? titleOf,
}) {
  final (:placed, :unplaced) = inOrderOfPlace(marks);
  final out = StringBuffer('# ${_plain(book.title)}\n');
  final facts = [
    if (book.authors.isNotEmpty) book.authorLine,
    if (book.year != null) '${book.year}',
  ].join(', ');
  if (facts.isNotEmpty) out.write('\n${_plain(facts)}\n');
  int? page;
  for (final mark in placed) {
    if (mark.anchor case PdfAnchor(:final pageIndex) when pageIndex != page) {
      page = pageIndex;
      out.write('\n## Page ${pageIndex + 1}\n');
    }
    _write(out, mark);
  }
  if (unplaced.isNotEmpty) out.write('\n## Without a page\n');
  for (final mark in unplaced) {
    _write(out, mark);
  }
  if (citing.isNotEmpty) out.write('\n## Linked notes\n');
  for (final (:note, cites: _) in citing) {
    out.write('\n### ${_plain(note.title.isEmpty ? untitled : note.title)}\n');
    final body = withoutLinks(note.body, titleOf: titleOf).trim();
    if (body.isNotEmpty) out.write('\n$body\n');
  }
  return '$out';
}

int _byPlace(Annotation a, Annotation b) {
  double top(PdfAnchor anchor) => anchor.rects.firstOrNull?.top ?? 0;
  final order = switch ((a.anchor, b.anchor)) {
    (final PdfAnchor a, final PdfAnchor b) when a.pageIndex != b.pageIndex =>
      a.pageIndex.compareTo(b.pageIndex),
    (final PdfAnchor a, final PdfAnchor b) => top(a).compareTo(top(b)),
    (EpubAnchor(cfi: final a), EpubAnchor(cfi: final b)) => EpubAnchor.compare(
      a,
      b,
    ),
    _ => 0,
  };
  return order != 0 ? order : a.id.compareTo(b.id);
}

void _write(StringBuffer out, Annotation mark) {
  if (mark.kind == AnnotationKind.ink) {
    out.write('\n*Written with the pen. The PDF export shows it.*\n');
  }
  if (mark.text case final text?) out.write('\n> ${_plain(text)}\n');
  // Already Markdown.
  if (mark.note case final note?) out.write('\n${note.trim()}\n');
}

/// Text of a book must not turn into headings, lists or links.
String _plain(String text) => text
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim()
    .replaceAllMapped(RegExp(r'[\\`*_\[\]<>~|]'), (match) => '\\${match[0]}')
    .replaceFirstMapped(
      RegExp(r'^(\d+)([.)] )'),
      (match) => '${match[1]}\\${match[2]}',
    )
    .replaceFirstMapped(RegExp(r'^([#+-])'), (match) => '\\${match[1]}');

/// The name of a file made from [book].
String fileNameOf(Book book, String extension, {String suffix = ''}) =>
    '${safeFileName(book.title)}$suffix.$extension';
