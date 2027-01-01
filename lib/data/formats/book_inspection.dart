import 'dart:io';
import 'dart:typed_data';

import '../book.dart';
import 'epub_metadata.dart';
import 'mobi_metadata.dart';
import 'pdf_metadata.dart';

/// Why a file cannot join the library.
enum BookProblem {
  notABook('is not a PDF, EPUB, MOBI or AZW3 file'),
  damaged('is damaged and cannot be read'),
  protected('is copy-protected'),
  unreadable('could not be opened'),
  anotherBook('is not the book that link leads to'),
  notSaved('could not be saved. This device may be full');

  const BookProblem(this.words);

  /// Completes a sentence that starts with the file's name.
  final String words;
}

class BookException implements Exception {
  const BookException(this.problem);

  final BookProblem problem;

  @override
  String toString() => 'BookException: ${problem.name}';
}

/// What a file says about itself. Anything missing is null or empty.
class BookMetadata {
  const BookMetadata({
    this.title,
    this.authors = const [],
    this.year,
    this.series,
    this.pageCount,
  });

  final String? title;
  final List<String> authors;
  final int? year;
  final String? series;
  final int? pageCount;
}

/// Tells what kind of book [file] is by its content, never by its name, and
/// reads its metadata. Throws a [BookException] when it is not a usable book.
(BookFormat, BookMetadata) inspectBook(RandomAccessFile file) {
  final bytes = FileBytes(file);
  if (bytes.length == 0) throw const BookException(BookProblem.damaged);
  final head = bytes.read(0, 1024);
  if (indexOfAscii(head, '%PDF-') >= 0) {
    return (BookFormat.pdf, readPdfMetadata(bytes));
  }
  if (indexOfAscii(head, 'PK\x03\x04') == 0) {
    return (BookFormat.epub, readEpubMetadata(bytes));
  }
  if (head.length > 68 && indexOfAscii(head, 'BOOKMOBI') == 60) {
    return readMobiMetadata(bytes);
  }
  throw const BookException(BookProblem.notABook);
}

/// Reads parts of a file without loading all of it.
class FileBytes {
  FileBytes(this._file) : length = _file.lengthSync();

  final RandomAccessFile _file;
  final int length;

  /// Up to [count] bytes from [start]; fewer at the end of the file.
  Uint8List read(int start, int count) {
    if (start < 0 || start >= length || count <= 0) return Uint8List(0);
    _file.setPositionSync(start);
    return _file.readSync(count);
  }

  /// Exactly [count] bytes, or the file is damaged.
  Uint8List readExactly(int start, int count) {
    final bytes = start + count > length ? null : read(start, count);
    if (bytes == null || bytes.length != count) {
      throw const BookException(BookProblem.damaged);
    }
    return bytes;
  }
}

/// Where [text] first appears in [bytes] at or after [from], or -1.
int indexOfAscii(Uint8List bytes, String text, [int from = 0]) {
  final first = text.codeUnitAt(0);
  final last = bytes.length - text.length;
  outer:
  for (var i = from; i <= last; i++) {
    if (bytes[i] != first) continue;
    for (var j = 1; j < text.length; j++) {
      if (bytes[i + j] != text.codeUnitAt(j)) continue outer;
    }
    return i;
  }
  return -1;
}

/// Decompresses [data], giving up past [limit] bytes: a tiny file can unpack
/// to fill the memory.
Uint8List inflate(Uint8List data, {bool raw = false, required int limit}) {
  final filter = RawZLibFilter.inflateFilter(raw: raw);
  final out = BytesBuilder(copy: false);
  void drain({required bool end}) {
    while (true) {
      final chunk = filter.processed(flush: end, end: end);
      if (chunk == null || chunk.isEmpty) return;
      out.add(chunk);
      if (out.length > limit) throw const BookException(BookProblem.damaged);
    }
  }

  const step = 1 << 16;
  for (var start = 0; start < data.length; start += step) {
    final end = start + step < data.length ? start + step : data.length;
    filter.process(data, start, end);
    drain(end: false);
  }
  drain(end: true);
  return out.takeBytes();
}

/// One line without control characters, or null when nothing is left.
String? cleanText(String? text) {
  final clean = text
      ?.replaceAll(RegExp('[\x00\uFFFD]'), '')
      .replaceAll(RegExp(r'[\x01-\x1f\x7f\s]+'), ' ')
      .trim();
  return clean == null || clean.isEmpty ? null : clean;
}

/// Splits `A; B`, `A & B` and `A and B`. Commas stay, because `Ahrens, Sönke`
/// is one person. Drops the `Unknown` that converters write.
List<String> splitAuthors(String? text) => [
  for (final part in (text ?? '').split(RegExp(r';|\s&\s|\sand\s')))
    if (cleanText(part) case final name? when name.toLowerCase() != 'unknown')
      name,
];

/// The first four-digit year in a date such as `2017-02-24`.
int? yearIn(String? date) {
  final digits = RegExp(r'\b[012]\d{3}(?!\d)').stringMatch(date ?? '');
  final year = digits == null ? null : int.parse(digits);
  // Converters write years such as 0101 when they know no date.
  return year == null || year < 1000 ? null : year;
}
