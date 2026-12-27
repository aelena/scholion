import 'dart:math';
import 'dart:ui';

import 'package:scholion/data/annotation.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/zettel.dart';
import 'package:scholion/data/zettel_repository.dart';

/// 50 themes with 100 quotes each, some of them shared, and 200 other notes.
void fillLargeGraph(LibraryDatabase database) {
  final random = Random(1);
  String word() {
    const parts = ['ba', 'ce', 'di', 'fo', 'gu', 'la', 'me', 'ni', 'ro', 'tu'];
    final number = (4000 * pow(random.nextDouble(), 3)).toInt() + 1000;
    return '$number'.split('').map((it) => parts[int.parse(it)]).join();
  }

  final quotes = List.generate(50, (_) => <Citation>[]);
  database.write((hlc) {
    for (var i = 0; i < 100; i++) {
      database.db.execute(
        'INSERT INTO books (book_id, sha256, format, title, authors_json, '
        "topics_json, updated_hlc) VALUES (?1, ?1, 'pdf', ?1, ?2, '[]', '')",
        ['bk_$i', '["Author $i"]'],
      );
    }
    final mark = database.db.prepare(
      'INSERT INTO annotations (id, book_id, kind, text, color, anchor_json, '
      "created_at, updated_hlc) VALUES (?, ?, 'highlight', ?, 'ochre', ?, "
      "'', '')",
    );
    for (var i = 0; i < 5000; i++) {
      final (id, book) = ('ann_$i', 'bk_${i % 100}');
      final text = [for (var j = 0; j < 20; j++) word()].join(' ');
      mark.execute([
        id,
        book,
        text,
        PdfAnchor(
          pageIndex: i % 300,
          rects: const [
            Rect.fromLTWH(0.1, 0.1, 0.5, 0.02),
            Rect.fromLTWH(0.1, 0.2, 0.5, 0.02),
          ],
        ).toJson(),
      ]);
      database.index(
        entityType: 'annotation',
        entityId: id,
        bookId: book,
        title: '',
        body: text,
      );
      final cite = Citation.of(annotationId: id, bookId: book);
      quotes[i % 50].add(cite);
      if (i % 10 == 0) quotes[random.nextInt(50)].add(cite);
    }
    mark.close();
  });
  final notes = ZettelRepository(database);
  final ids = [for (var i = 0; i < 50; i++) 'z_${'$i'.padLeft(26, '0')}'];
  for (var i = 0; i < 50; i++) {
    notes.restore(
      Zettel(
        id: ids[i],
        title: 'theme ${word()}',
        body: '',
        createdAt: '',
        tags: const [themeTag],
        sources: quotes[i],
        links: [NoteLink.of(ids[(i * 7 + 3) % 50], LinkRelation.extending)],
      ),
    );
  }
  for (var i = 0; i < 200; i++) {
    final note = notes.add(title: 'note $i', source: quotes[i % 50][i % 90]);
    notes.link(note.id, ids[random.nextInt(50)], LinkRelation.supports);
  }
}
