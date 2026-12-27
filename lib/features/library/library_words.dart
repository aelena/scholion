import 'book.dart';

const _numbers = [
  'no', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', //
  'nine', 'ten', 'eleven', 'twelve',
];

/// `nine books`, `one highlight`, `240 books`.
String countOf(int count, String singular) {
  final number = count < _numbers.length ? _numbers[count] : '$count';
  return '$number $singular${count == 1 ? '' : 's'}';
}

/// The library's wording for a book.
extension BookWords on Book {
  /// Beside the title in the list. Empty for an unread book on this device.
  String get stateLabel {
    if (!isOnDevice) return 'in OneDrive';
    if (isFinished) return 'finished';
    return currentPage == null ? '' : 'page $currentPage';
  }

  /// `pdf · 1625 · 312 pages`
  String get factsLabel => [
    format.name,
    if (year != null) '$year',
    if (pageCount != null) '$pageCount pages',
  ].join(' · ');

  /// What pressing the main action would do.
  String get openLabel {
    if (!isOnDevice) return 'download';
    if (isFinished) return 'reread';
    return currentPage == null ? 'read' : 'continue';
  }

  String get marksLabel {
    if (highlightCount == 0 && noteCount == 0) return 'Nothing marked yet.';
    return [
      if (highlightCount > 0) countOf(highlightCount, 'highlight'),
      if (noteCount > 0) countOf(noteCount, 'note'),
    ].join(', ');
  }
}
