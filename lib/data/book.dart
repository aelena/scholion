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
    required this.id,
    required this.title,
    required this.authors,
    required this.year,
    required this.format,
    this.series,
    this.pageCount,
    this.tags = const [],
    this.topics = const [],
    this.currentPage,
    this.isFinished = false,
    this.isOnDevice = true,
    this.isUploaded = true,
    this.highlightCount = 0,
    this.noteCount = 0,
    this.inkCount = 0,
    this.markCount = 0,
    this.recentMarks = const [],
  });

  final String id;
  final String title;
  final List<String> authors;
  final int? year;
  final String? series;
  final BookFormat format;
  final int? pageCount;
  final List<String> tags;
  final List<String> topics;

  /// Null until the book has been opened.
  final int? currentPage;
  final bool isFinished;
  final bool isOnDevice;

  /// Whether its file can be fetched again after it is removed here.
  final bool isUploaded;
  final int highlightCount;
  final int noteCount;

  /// Pieces of writing with the pen.
  final int inkCount;

  /// Everything that would be lost with the book. A highlight with a note counts
  /// once.
  final int markCount;
  final List<Mark> recentMarks;

  bool get isReading => currentPage != null && !isFinished;
  bool get isUnread => currentPage == null && !isFinished;

  String get authorLine => authors.join(', ');

  /// The same book with every detail the user can edit replaced.
  Book withDetails({
    required String title,
    required List<String> authors,
    required int? year,
    required String? series,
    required List<String> tags,
    required List<String> topics,
  }) => Book(
    id: id,
    title: title,
    authors: authors,
    year: year,
    series: series,
    format: format,
    pageCount: pageCount,
    tags: tags,
    topics: topics,
    currentPage: currentPage,
    isFinished: isFinished,
    isOnDevice: isOnDevice,
    isUploaded: isUploaded,
    highlightCount: highlightCount,
    noteCount: noteCount,
    inkCount: inkCount,
    markCount: markCount,
    recentMarks: recentMarks,
  );
}
