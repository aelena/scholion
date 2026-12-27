import 'book.dart';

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

class TopicFilter extends LibraryFilter {
  const TopicFilter(this.label);

  @override
  final String label;

  @override
  bool matches(Book book) => book.topics.contains(label);

  @override
  bool operator ==(Object other) =>
      other is TopicFilter && other.label == label;

  @override
  int get hashCode => label.hashCode;
}

/// Every topic in [books], alphabetically.
List<TopicFilter> topicsOf(Iterable<Book> books) {
  final names = {for (final book in books) ...book.topics}.toList()..sort();
  return [for (final name in names) TopicFilter(name)];
}
