import 'dart:convert';

/// Where the user is in a book. Stored per device as JSON with a `type`.
sealed class ReadingPosition {
  const ReadingPosition();

  /// Null for anything this version cannot read, which opens the book at its
  /// beginning instead of failing.
  static ReadingPosition? tryParse(String? json) {
    if (json == null) return null;
    try {
      if (jsonDecode(json) case final Map<String, Object?> all) {
        return switch (all) {
          {'type': 'pdf', 'page_index': final int pageIndex, 'y': final num y}
              when pageIndex >= 0 =>
            PdfPosition(
              pageIndex: pageIndex,
              y: y.toDouble().clamp(0, 1),
              zoom: switch (all['zoom']) {
                final num zoom when zoom > 0 => zoom.toDouble(),
                _ => null,
              },
            ),
          {
            'type': 'epub',
            'cfi': final String cfi,
            'page': final int page,
            'page_count': final int pageCount,
          }
              when page >= 1 && page <= pageCount =>
            EpubPosition(cfi: cfi, pageNumber: page, pageCount: pageCount),
          _ => null,
        };
      }
    } on FormatException {
      // Treated like any other unreadable position.
    }
    return null;
  }

  /// Starts at 1.
  int get pageNumber;

  Map<String, Object?> toJson();
}

/// The point of a PDF at the middle of the window.
class PdfPosition extends ReadingPosition {
  const PdfPosition({required this.pageIndex, required this.y, this.zoom});

  /// Starts at 0.
  final int pageIndex;

  /// From 0 at the top of the page to 1 at its bottom.
  final double y;

  /// Compared with the normal page width. Null when that is what is shown.
  final double? zoom;

  @override
  int get pageNumber => pageIndex + 1;

  @override
  Map<String, Object?> toJson() => {
    'type': 'pdf',
    'page_index': pageIndex,
    'y': y,
    'zoom': ?zoom,
  };
}

/// The first words in the window of an EPUB, MOBI or AZW3 book.
class EpubPosition extends ReadingPosition {
  const EpubPosition({
    required this.cfi,
    required this.pageNumber,
    required this.pageCount,
  });

  /// An EPUB canonical fragment identifier. It names words, not a page, so it
  /// holds at every text size.
  final String cfi;

  @override
  final int pageNumber;

  /// Known only once the book has been opened, unlike that of a PDF.
  final int pageCount;

  @override
  Map<String, Object?> toJson() => {
    'type': 'epub',
    'cfi': cfi,
    'page': pageNumber,
    'page_count': pageCount,
  };
}
