enum BookFormat { pdf, epub, mobi, azw3 }

/// A highlighted passage quoted in a book's details.
class Mark {
  const Mark(this.text, this.place);

  final String text;

  /// Where it is, as a reader would cite it: `p. 204`, `§ 105`.
  final String place;
}

/// A book as the library shows it. Field names follow docs/schema.
class Book {
  const Book({
    required this.title,
    required this.authors,
    required this.year,
    required this.format,
    this.pageCount,
    this.topics = const [],
    this.currentPage,
    this.isFinished = false,
    this.isOnDevice = true,
    this.highlightCount = 0,
    this.noteCount = 0,
    this.recentMarks = const [],
  });

  final String title;
  final List<String> authors;
  final int? year;
  final BookFormat format;
  final int? pageCount;
  final List<String> topics;

  /// Null until the book has been opened.
  final int? currentPage;
  final bool isFinished;
  final bool isOnDevice;
  final int highlightCount;
  final int noteCount;
  final List<Mark> recentMarks;

  bool get isReading => currentPage != null && !isFinished;
  bool get isUnread => currentPage == null && !isFinished;

  String get authorLine => authors.join(', ');
}
