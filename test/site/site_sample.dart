import 'package:scholion/data/book.dart';
import 'package:scholion/data/book_repository.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/reading_position.dart';
import 'package:scholion/data/zettel.dart';
import 'package:scholion/data/zettel_repository.dart';

import '../graph_sample.dart';

/// The library on the website: the books, quotes and themes of the graph's
/// screens, with the details a reader would have filled in.
void fillSiteLibrary(LibraryDatabase database) {
  fillGraph(database);
  final books = BookRepository(database);
  for (final (id, year, pages, page, topics) in _details) {
    final book = books.byId(id)!;
    books
      ..saveDetails(
        book.withDetails(
          title: book.title,
          authors: book.authors,
          year: year,
          series: null,
          tags: const [],
          topics: topics,
        ),
      )
      ..setLocalFile(id, localPath: id, pageCount: pages);
    if (page != null) {
      books.savePosition(
        id,
        PdfPosition(pageIndex: page - 1, y: 0),
        openedAt: DateTime.utc(2026, 12, 27),
      );
    }
  }
  for (final (id, title, author, year, topics) in _unread) {
    books.add(
      Book(
        id: id,
        title: title,
        authors: [author],
        year: year,
        format: BookFormat.epub,
        topics: topics,
      ),
      sha256: id,
      localPath: id,
    );
  }
  ZettelRepository(database).add(
    title: 'An essay on attention',
    body: 'What we attend to is what we will have lived.',
    tags: const [projectTag],
    books: const ['bk_james', 'bk_bacon'],
  );
}

/// Book, year, pages, the page it is open at, and topics.
const _details = [
  ('bk_wattles', 1910, 128, null, ['belief']),
  ('bk_allen', 1903, 72, null, ['belief', 'habit']),
  ('bk_coue', 1922, 96, 31, ['belief']),
  ('bk_lebon', 1895, 230, 88, ['crowds']),
  ('bk_machiavelli', 1532, 164, null, ['crowds']),
  ('bk_bernays', 1928, 168, null, ['crowds']),
  ('bk_james', 1890, 689, 402, ['attention', 'habit']),
  ('bk_bacon', 1625, 312, 204, ['attention', 'method']),
  ('bk_marcus', 180, 256, 57, ['habit']),
];

const _unread = [
  (
    'bk_gracian',
    'Oráculo manual y arte de prudencia',
    'Baltasar Gracián',
    1647,
    ['method'],
  ),
];

/// Francis Bacon, "Of Studies", 1625, without its last lines.
const ofStudies =
    'Studies serve for delight, for ornament, and for ability. Their chief '
    'use for delight, is in privateness and retiring; for ornament, is in '
    'discourse; and for ability, is in the judgment, and disposition of '
    'business. For expert men can execute, and perhaps judge of particulars, '
    'one by one; but the general counsels, and the plots and marshalling of '
    'affairs, come best, from those that are learned. To spend too much time '
    'in studies is sloth; to use them too much for ornament, is affectation; '
    'to make judgment wholly by their rules, is the humor of a scholar. They '
    'perfect nature, and are perfected by experience: for natural abilities '
    'are like natural plants, that need pruning, by study; and studies '
    'themselves, do give forth directions too much at large, except they be '
    'bounded in by experience. Crafty men contemn studies, simple men admire '
    'them, and wise men use them; for they teach not their own use; but that '
    'is a wisdom without them, and above them, won by observation. Read not '
    'to contradict and confute; nor to believe and take for granted; nor to '
    'find talk and discourse; but to weigh and consider. Some books are to '
    'be tasted, others to be swallowed, and some few to be chewed and '
    'digested; that is, some books are to be read only in parts; others to '
    'be read, but not curiously; and some few to be read wholly, and with '
    'diligence and attention. Some books also may be read by deputy, and '
    'extracts made of them by others; but that would be only in the less '
    'important arguments, and the meaner sort of books, else distilled books '
    'are like common distilled waters, flashy things. Reading maketh a full '
    'man; conference a ready man; and writing an exact man. And therefore, '
    'if a man write little, he had need have a great memory; if he confer '
    'little, he had need have a present wit: and if he read little, he had '
    'need have much cunning, to seem to know, that he doth not. Histories '
    'make men wise; poets witty; the mathematics subtle; natural philosophy '
    'deep; moral grave; logic and rhetoric able to contend.';
