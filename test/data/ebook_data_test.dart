import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/book_repository.dart';
import 'package:scholion/data/book_text.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/reading_position.dart';

void main() {
  group('how text looks', () {
    test('survives being stored', () {
      const text = BookText(
        size: 1.4,
        font: TextFont.garamond,
        spacing: LineSpacing.open,
        width: LineWidth.wide,
        flow: PageFlow.scrolling,
      );
      expect(BookText.parse(text.toJson()), text);
    });

    test('falls back to the usual where it cannot be read', () {
      for (final json in [null, '', 'oops', '[]', '{}', '{"size":"big"}']) {
        expect(BookText.parse(json), const BookText(), reason: json);
      }
      expect(
        BookText.parse('{"size":99,"font":"from the future","flow":"pages"}'),
        const BookText(size: BookText.maxSize),
      );
    });

    test('has sizes that stay readable', () {
      expect(const BookText().copyWith(size: 0.1).size, BookText.minSize);
      expect(const BookText().copyWith(size: 10).size, BookText.maxSize);
    });
  });

  group('an anchor in an e-book', () {
    test('survives being stored', () {
      const anchor = EpubAnchor(
        cfi: 'epubcfi(/6/6!/4/56,/1:0,/1:34)',
        prefix: 'before ',
        suffix: ' after',
      );
      final read = Anchor.tryParse(anchor.toJson())! as EpubAnchor;
      expect(
        (read.cfi, read.prefix, read.suffix),
        (anchor.cfi, 'before ', ' after'),
      );
    });

    test('is ordered as the words are in the book', () {
      const inOrder = [
        'epubcfi(/6/4!/4/2)',
        'epubcfi(/6/4!/4/10,/1:0,/1:4)',
        'epubcfi(/6/4!/4/10,/1:5,/3:4)',
        'epubcfi(/6/4[chapter9]!/4/12)',
        'epubcfi(/6/10!/4/2,/1:0,/1:9)',
      ];
      final mixed = [...inOrder.reversed]..sort(EpubAnchor.compare);
      expect(mixed, inOrder);
    });
  });

  test('the place and the text of an e-book stay on this device', () async {
    final database = await LibraryDatabase.open(null);
    addTearDown(database.close);
    final books = BookRepository(database)
      ..add(
        const Book(
          id: 'bk_1',
          title: 'The Essays',
          authors: [],
          year: null,
          format: BookFormat.epub,
        ),
        sha256: 'x',
        localPath: 'books/bk_1/file.epub',
      );
    int waiting() =>
        database.db.select('SELECT count(*) AS n FROM sync_outbox').single['n']!
            as int;
    final before = waiting();
    books
      ..savePosition(
        'bk_1',
        const EpubPosition(cfi: 'epubcfi(/6/4)', pageNumber: 6, pageCount: 20),
        openedAt: DateTime.utc(2026),
      )
      ..saveText(const BookText(size: 1.2));
    expect(waiting(), before);
    expect(books.text, const BookText(size: 1.2));
    final book = books.all().single;
    expect((book.currentPage, book.pageCount), (6, 20));
    expect((books.position('bk_1')! as EpubPosition).cfi, 'epubcfi(/6/4)');
  });
}
