import 'dart:io';

import '../../data/book.dart';
import '../../data/reading_position.dart';

/// One opened book: its file, where to start, and where to keep the place.
class ReadingSession {
  const ReadingSession({
    required this.book,
    required this.file,
    required this.start,
    required this.onMoved,
  });

  final Book book;
  final File file;

  /// Null when the book has not been read on this device.
  final ReadingPosition? start;

  /// Keeps the user's place. Fast enough to call while reading.
  final void Function(ReadingPosition position) onMoved;
}
