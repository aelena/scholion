import '../../data/book.dart';
import 'library_controller.dart';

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
    if (!isOnDevice) return needsImport ? 'file removed' : 'in OneDrive';
    if (isFinished) return 'finished';
    return currentPage == null ? '' : 'page $currentPage';
  }

  /// `pdf · 1625 · 312 pages`
  String get factsLabel => [
    format.name,
    if (year != null) '$year',
    if (pageCount != null) '$pageCount pages',
  ].join(' · ');

  /// Other formats wait for Milestone 5, and downloading for Milestone 3.
  bool get canRead => isOnDevice && format == BookFormat.pdf;

  /// Its file was removed before it was ever uploaded.
  bool get needsImport => !isOnDevice && !isUploaded;

  /// What pressing the main action would do.
  String get openLabel {
    if (!isOnDevice) return needsImport ? 'import again' : 'download';
    if (isFinished) return 'reread';
    return currentPage == null ? 'read' : 'continue';
  }

  String get marksLabel {
    if (highlightCount + noteCount + inkCount == 0) {
      return 'Nothing marked yet.';
    }
    return [
      if (highlightCount > 0) countOf(highlightCount, 'highlight'),
      if (noteCount > 0) countOf(noteCount, 'note'),
      if (inkCount > 0) countOf(inkCount, 'pen note'),
    ].join(', ');
  }
}

extension ImportWords on ImportReport {
  /// `importing 12 of 200`, then `Three books added, one already here.`
  String get label {
    final current = done < total ? done + 1 : total;
    if (isRunning) return 'importing $current of $total';
    if (total == 0) return 'No books found there.';
    final parts = [
      if (added > 0) '${countOf(added, 'book')} added',
      if (alreadyHere > 0) '${countOf(alreadyHere, 'book')} already here',
      if (failures.isNotEmpty) '${countOf(failures.length, 'file')} left out',
    ];
    if (parts.isEmpty) return 'Nothing was added.';
    final text = parts.join(', ');
    return '${text[0].toUpperCase()}${text.substring(1)}.';
  }
}
