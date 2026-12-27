/// One line of a book's table of contents, whatever the book's format.
class ContentsEntry {
  const ContentsEntry({
    required this.title,
    this.target,
    this.place = '',
    this.children = const [],
  });

  final String title;

  /// What the reader engine needs to go there. Null for a line that leads
  /// nowhere, such as a mere heading.
  final Object? target;

  /// Where it is, as shown beside the title. A page number in a PDF.
  final String place;

  final List<ContentsEntry> children;
}

/// Every entry of [entries] and below, in reading order.
Iterable<ContentsEntry> allEntries(List<ContentsEntry> entries) sync* {
  for (final entry in entries) {
    yield entry;
    yield* allEntries(entry.children);
  }
}

/// The entries above [entry], outermost first. Empty when it is at the top.
List<ContentsEntry> entriesAbove(
  List<ContentsEntry> entries,
  ContentsEntry entry,
) {
  List<ContentsEntry>? find(List<ContentsEntry> level) {
    for (final candidate in level) {
      if (identical(candidate, entry)) return const [];
      final below = find(candidate.children);
      if (below != null) return [candidate, ...below];
    }
    return null;
  }

  return find(entries) ?? const [];
}
