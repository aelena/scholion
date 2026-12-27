import 'dart:io';

import '../../data/book.dart';
import '../../data/reading_position.dart';
import '../annotations/annotations_controller.dart';

/// One opened book: its file, what is marked in it, where to start, and where
/// to keep the place.
class ReadingSession {
  const ReadingSession({
    required this.book,
    required this.file,
    required this.start,
    required this.annotations,
    required this.onMoved,
  });

  final Book book;
  final File file;

  /// Its highlights and notes.
  final AnnotationsController annotations;

  /// Null when the book has not been read on this device.
  final ReadingPosition? start;

  /// Keeps the user's place. Fast enough to call while reading.
  final void Function(ReadingPosition position) onMoved;
}
