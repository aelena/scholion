import 'dart:convert';

/// Where the user is in a PDF: the point at the middle of the window.
///
/// Stored per device as JSON with a `type`, so that EPUB can add its own.
class ReadingPosition {
  const ReadingPosition({required this.pageIndex, required this.y, this.zoom});

  /// Null for anything this version cannot read, which opens the book at its
  /// beginning instead of failing.
  static ReadingPosition? tryParse(String? json) {
    if (json == null) return null;
    try {
      if (jsonDecode(json)
          case {
                'type': 'pdf',
                'page_index': final int pageIndex,
                'y': final num y,
              } &&
              final Map<String, Object?> all
          when pageIndex >= 0) {
        return ReadingPosition(
          pageIndex: pageIndex,
          y: y.toDouble().clamp(0, 1),
          zoom: switch (all['zoom']) {
            final num zoom when zoom > 0 => zoom.toDouble(),
            _ => null,
          },
        );
      }
    } on FormatException {
      // Treated like any other unreadable position.
    }
    return null;
  }

  /// Starts at 0.
  final int pageIndex;

  /// From 0 at the top of the page to 1 at its bottom.
  final double y;

  /// Compared with the normal page width. Null when that is what is shown.
  final double? zoom;

  int get pageNumber => pageIndex + 1;

  Map<String, Object?> toJson() => {
    'type': 'pdf',
    'page_index': pageIndex,
    'y': y,
    'zoom': ?zoom,
  };
}
