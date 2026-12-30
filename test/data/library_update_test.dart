import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/annotation_repository.dart';
import 'package:scholion/data/book_repository.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/zettel_repository.dart';
import 'package:sqlite3/sqlite3.dart';

const _hlc = '2026-12-27T08:54:00.000Z-0000-devA';

/// What a user has written, in the columns that every version has had.
const _library = [
  "INSERT INTO local_state VALUES ('device_id', 'devA'), ('last_hlc', '$_hlc')",
  'INSERT INTO books (book_id, sha256, format, title, authors_json, '
      "updated_hlc) VALUES ('bk_1', 'x', 'pdf', 'The Essays', "
      "'[\"Francis Bacon\"]', '$_hlc')",
  'INSERT INTO book_local (book_id, local_path) '
      "VALUES ('bk_1', 'books/x.pdf')",
  'INSERT INTO annotations (id, book_id, kind, text, note_md, color, '
      "anchor_json, created_at, updated_hlc) VALUES ('ann_1', 'bk_1', "
      "'highlight', 'Read not to contradict', 'Compare Montaigne', 'ochre', "
      '\'{"type":"pdf","page_index":203,"rects":[{"x":0.1,"y":0.1,"w":0.5,'
      '"h":0.02}],"quote":{"prefix":"","suffix":""}}\', '
      "'2026-12-27T08:54:00Z', '$_hlc')",
  'INSERT INTO search_entries (id, entity_type, entity_id, book_id) '
      "VALUES (1, 'annotation', 'ann_1', 'bk_1')",
  "INSERT INTO search_fts (rowid, title, body) VALUES (1, '', "
      "'Read not to contradict Compare Montaigne')",
  'INSERT INTO zettels (id, title, body_md, sources_json, created_at, '
      "updated_hlc) VALUES ('z_1', 'Attention', 'Read with care.', "
      '\'[{"annotation_id":"ann_1","book_id":"bk_1"}]\', '
      "'2026-12-27T08:54:00Z', '$_hlc')",
  "INSERT INTO edges VALUES ('z_1', 'ann_1', 'cites')",
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final scripts =
      Directory('docs/schema')
          .listSync()
          .whereType<File>()
          .where((file) => file.path.endsWith('.sql'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  // The first version was never able to store anything.
  for (var version = 2; version <= scripts.length; version++) {
    test('a library of database version $version keeps everything', () async {
      final folder = Directory.systemTemp.createTempSync('scholion');
      addTearDown(() => folder.deleteSync(recursive: true));
      final path = '${folder.path}/library.db';
      final old = sqlite3.open(path);
      for (final script in scripts.take(version)) {
        old.execute(script.readAsStringSync());
      }
      _library.forEach(old.execute);
      old
        ..userVersion = version
        ..close();

      final database = await LibraryDatabase.open(path);
      addTearDown(database.close);
      expect(database.db.userVersion, scripts.length);
      expect(database.deviceId, 'devA');
      final books = BookRepository(database);
      final book = books.byId('bk_1')!;
      expect(
        (book.title, book.authors.single),
        ('The Essays', 'Francis Bacon'),
      );
      expect((book.highlightCount, book.noteCount), (1, 1));
      expect(books.localPath('bk_1'), 'books/x.pdf');
      expect(books.search('contradict montaigne'), {'bk_1'});
      final mark = AnnotationRepository(database).ofBook('bk_1').single;
      expect(mark.text, 'Read not to contradict');
      expect(mark.note, 'Compare Montaigne');
      final notes = ZettelRepository(database);
      expect(notes.byId('z_1')!.body, 'Read with care.');
      expect(notes.cited('z_1'), hasLength(1));
      expect(
        database.db.select('PRAGMA integrity_check').single.values.single,
        'ok',
      );
    });
  }
}
