import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../data/book.dart';
import '../../data/book_text.dart';
import '../../data/ink.dart';
import '../../data/reading_position.dart';
import '../annotations/annotations_controller.dart';
import '../zettels/notes_controller.dart';

/// One opened book: its file, what is marked in it, where to start, and where
/// to keep the place.
class ReadingSession {
  const ReadingSession({
    required this.book,
    required this.file,
    required this.start,
    required this.annotations,
    required this.notes,
    required this.onMoved,
    this.annotationId,
    this.page,
    this.words,
    this.text = const BookText(),
    this.onText,
    this.pen = const Pen(),
    this.onPen,
  });

  final Book book;
  final File file;

  /// Its highlights and notes.
  final AnnotationsController annotations;

  /// The user's linked notes, which can cite a highlight.
  final NotesController notes;

  /// The highlight to show first, instead of [start].
  final String? annotationId;

  /// The page of a PDF to show first, from 1, when there is no such highlight.
  final int? page;

  /// Words of an e-book to look for first, when there is no such highlight.
  final String? words;

  /// The pen as it was left, and where to keep what changes about it.
  final Pen pen;
  final ValueChanged<Pen>? onPen;

  /// Null when the book has not been read on this device.
  final ReadingPosition? start;

  /// How the user likes the text of e-books, and where to keep a change.
  final BookText text;
  final ValueChanged<BookText>? onText;

  /// Keeps the user's place. Fast enough to call while reading.
  final void Function(ReadingPosition position) onMoved;
}
