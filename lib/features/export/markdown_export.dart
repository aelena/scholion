import '../../data/annotation.dart';
import '../../data/book.dart';
import 'linked_notes_export.dart';

/// Everything marked in [book] as Markdown, in the order of its pages.
String notesAsMarkdown(Book book, List<Annotation> marks) {
  final placed = [
    for (final mark in marks)
      if (mark.anchor != null) mark,
  ]..sort(_byPlace);
  final unplaced = marks.where((mark) => mark.anchor == null);
  final out = StringBuffer('# ${_plain(book.title)}\n');
  final facts = [
    if (book.authors.isNotEmpty) book.authorLine,
    if (book.year != null) '${book.year}',
  ].join(', ');
  if (facts.isNotEmpty) out.write('\n${_plain(facts)}\n');
  int? page;
  for (final mark in placed) {
    if (mark.anchor!.pageIndex != page) {
      page = mark.anchor!.pageIndex;
      out.write('\n## Page ${page + 1}\n');
    }
    _write(out, mark);
  }
  if (unplaced.isNotEmpty) out.write('\n## Without a page\n');
  for (final mark in unplaced) {
    _write(out, mark);
  }
  return '$out';
}

int _byPlace(Annotation a, Annotation b) {
  final byPage = a.anchor!.pageIndex.compareTo(b.anchor!.pageIndex);
  if (byPage != 0) return byPage;
  double top(Annotation mark) => mark.anchor!.rects.firstOrNull?.top ?? 0;
  final byTop = top(a).compareTo(top(b));
  return byTop != 0 ? byTop : a.id.compareTo(b.id);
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
