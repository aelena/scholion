import '../../data/book.dart';
import '../../data/note_text.dart';
import '../../data/zettel.dart';
import 'sort_key.dart';

/// One choice in the column of words beside the library.
sealed class LibraryFilter {
  const LibraryFilter();

  String get label;
  bool matches(Book book);
}

enum ShelfFilter implements LibraryFilter {
  all('all'),
  reading('reading'),
  unread('unread'),
  onThisDevice('on this device');

  const ShelfFilter(this.label);

  @override
  final String label;

  @override
  bool matches(Book book) => switch (this) {
    all => true,
    reading => book.isReading,
    unread => book.isUnread,
    onThisDevice => book.isOnDevice,
  };
}

/// The books of one project.
class ProjectFilter extends LibraryFilter {
  ProjectFilter(Project project)
    : id = project.id,
      label = project.title.isEmpty ? untitled : project.title,
      _books = project.books.toSet();

  final String id;

  @override
  final String label;
  final Set<String> _books;

  @override
  bool matches(Book book) => _books.contains(book.id);

  @override
  bool operator ==(Object other) => other is ProjectFilter && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// The kinds of detail a book can be filtered by, in the order shown.
enum FilterKind {
  topic('topics'),
  tag('tags'),
  format('formats'),
  author('authors');

  const FilterKind(this.heading);

  final String heading;

  List<String> _valuesOf(Book book) => switch (this) {
    topic => book.topics,
    tag => book.tags,
    format => [book.format.name],
    author => book.authors,
  };
}

class DetailFilter extends LibraryFilter {
  const DetailFilter(this.kind, this.label);

  final FilterKind kind;

  @override
  final String label;

  @override
  bool matches(Book book) => kind._valuesOf(book).contains(label);

  @override
  bool operator ==(Object other) =>
      other is DetailFilter && other.kind == kind && other.label == label;

  @override
  int get hashCode => Object.hash(kind, label);
}

/// Every value found in [books], alphabetically, for each kind that would
/// narrow the list. A library of one format needs no format filter.
Map<FilterKind, List<DetailFilter>> detailFiltersOf(Iterable<Book> books) {
  final found = {for (final kind in FilterKind.values) kind: <String>{}};
  for (final book in books) {
    for (final kind in FilterKind.values) {
      found[kind]!.addAll(kind._valuesOf(book));
    }
  }
  return {
    for (final MapEntry(key: kind, value: names) in found.entries)
      if (names.length > (kind == FilterKind.format ? 1 : 0))
        kind: [
          for (final (_, name) in [
            for (final name in names) (sortKey(name), name),
          ]..sort((a, b) => a.$1.compareTo(b.$1)))
            DetailFilter(kind, name),
        ],
  };
}
