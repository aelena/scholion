import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/features/library/library_filter.dart';
import 'package:scholion/features/library/library_words.dart';

import '../ui/sample_library.dart';

Book _book({
  int? currentPage,
  bool isFinished = false,
  bool isOnDevice = true,
  int highlights = 0,
  int notes = 0,
}) => Book(
  id: 'bk_t',
  title: 'T',
  authors: const ['A', 'B'],
  year: null,
  format: BookFormat.epub,
  currentPage: currentPage,
  isFinished: isFinished,
  isOnDevice: isOnDevice,
  highlightCount: highlights,
  noteCount: notes,
);

void main() {
  test('counts read as words up to twelve', () {
    expect(countOf(0, 'book'), 'no books');
    expect(countOf(1, 'book'), 'one book');
    expect(countOf(12, 'book'), 'twelve books');
    expect(countOf(13, 'book'), '13 books');
  });

  test('state and main action follow how far the book was read', () {
    final cases = {
      _book(): ('', 'read'),
      _book(currentPage: 7): ('page 7', 'continue'),
      _book(currentPage: 7, isFinished: true): ('finished', 'reread'),
      _book(isOnDevice: false): ('in OneDrive', 'download'),
    };
    cases.forEach((book, expected) {
      expect((book.stateLabel, book.openLabel), expected);
    });
  });

  test('details leave out what is not known', () {
    expect(_book().factsLabel, 'epub');
    expect(sampleLibrary.first.factsLabel, 'pdf · 1625 · 312 pages');
    expect(_book().marksLabel, 'Nothing marked yet.');
    expect(_book(notes: 2).marksLabel, 'two notes');
    expect(
      _book(highlights: 1, notes: 1).marksLabel,
      'one highlight, one note',
    );
  });

  test('a finished book is neither being read nor unread', () {
    final book = _book(currentPage: 7, isFinished: true);
    expect(ShelfFilter.reading.matches(book), isFalse);
    expect(ShelfFilter.unread.matches(book), isFalse);
    expect(ShelfFilter.all.matches(book), isTrue);
  });

  test('topics are listed once each, alphabetically', () {
    final topics = detailFiltersOf(sampleLibrary)[FilterKind.topic]!;
    expect(topics.map((topic) => topic.label), [
      'attention',
      'method',
      'prudence',
      'the self',
    ]);
  });
}
