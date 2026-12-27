import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/book_files.dart';
import 'package:scholion/data/formats/book_inspection.dart';
import 'package:scholion/data/ink.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/features/library/library_controller.dart';
import 'package:scholion/features/library/library_words.dart';

import '../data/sample_files.dart';

void main() {
  late Directory folder;
  late Directory source;
  late LibraryDatabase database;
  late LibraryController library;

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('scholion');
    source = Directory('${folder.path}/source')..createSync();
    database = await LibraryDatabase.open(null);
    library = LibraryController(
      database,
      BookFiles(Directory('${folder.path}/library')..createSync()),
    );
  });
  tearDown(() {
    library.dispose();
    folder.deleteSync(recursive: true);
  });

  String write(String name, List<int> bytes) {
    final file = File('${source.path}/$name')..createSync(recursive: true);
    file.writeAsBytesSync(bytes);
    return file.path;
  }

  Iterable<File> kept() =>
      Directory('${folder.path}/library')
          .listSync(recursive: true)
          .whereType<File>();

  test('copies the file and leaves the original alone', () async {
    final bytes = pdfFile(info: '/Title (Ethica) /Author (Spinoza)');
    final path = write('scan_01.pdf', bytes);
    await library.importFiles([path]);
    expect(library.books.single.title, 'Ethica');
    expect(library.import!.label, 'One book added.');
    expect(File(path).readAsBytesSync(), bytes);
    final id = bookIdOf('${sha256.convert(bytes)}');
    expect(kept().single.uri.path, endsWith('books/$id/file.pdf'));
    expect(kept().single.readAsBytesSync(), bytes);
  });

  test('the same file twice makes one book, whatever its name', () async {
    final first = write('a.pdf', pdfFile(info: '/Title (One)'));
    final second = write('b.pdf', pdfFile(info: '/Title (One)'));
    await library.importFiles([first, second]);
    await library.importFiles([first]);
    expect(library.books, hasLength(1));
    expect(library.import!.label, 'One book already here.');
    expect(kept(), hasLength(1));
  });

  test('a book whose file went missing gets it back', () async {
    final path = write('a.pdf', pdfFile(info: '/Title (One)'));
    await library.importFiles([path]);
    kept().single.deleteSync();
    await library.importFiles([path]);
    expect(library.books, hasLength(1));
    expect(kept(), hasLength(1));
  });

  test('bad files are named with a reason and stop nothing', () async {
    await library.importFiles([
      write('broken.pdf', '%PDF-1.4 oops'.codeUnits),
      write('letter.docx', zipFile({'word/document.xml': '<a/>'})),
      '${source.path}/gone.pdf',
      write('My_Good_Book.pdf', pdfFile()),
    ]);
    expect(library.import!.failures, [
      (name: 'broken.pdf', problem: BookProblem.damaged),
      (name: 'letter.docx', problem: BookProblem.notABook),
      (name: 'gone.pdf', problem: BookProblem.unreadable),
    ]);
    expect(library.import!.label, 'One book added, three files left out.');
    expect(library.books.single.title, 'My Good Book');
    expect(kept(), hasLength(1));
  });

  test('a folder is searched to the bottom, for books only', () async {
    write('one.pdf', pdfFile(info: '/Title (One)'));
    write('deep/er/two.EPUB', epubFile('<dc:title>Two</dc:title>'));
    write('notes.txt', 'no'.codeUnits);
    write('._one.pdf', 'no'.codeUnits);
    await library.importFolder(source.path);
    expect(library.books.map((book) => book.title), ['One', 'Two']);
    expect(library.import!.failures, isEmpty);
  });

  test('books stand by title, without regard to accents', () async {
    for (final title in ['Zadig', 'Eza', 'Emma']) {
      await library.importFiles([
        write('$title.epub', epubFile('<dc:title>$title</dc:title>')),
      ]);
    }
    final eza = library.books[1];
    library.save(
      eza.withDetails(
        title: '¡Él!',
        authors: const [],
        year: null,
        series: null,
        tags: const [],
        topics: const [],
      ),
    );
    expect(library.books.map((it) => it.title), ['¡Él!', 'Emma', 'Zadig']);
    expect(library.search('el'), {eza.id});
  });

  test('200 files import in steps that leave the interface free', () async {
    /// The longest time that something held this isolate during one import.
    Future<Duration> longestHold(int round) async {
      final paths = [
        for (var i = 0; i < 200; i++)
          write('$round-$i.pdf', pdfFile(info: '/Title (Book $round-$i)')),
      ];
      // Anything that held this isolate would show up between two ticks.
      var longest = Duration.zero;
      final watch = Stopwatch()..start();
      var isDone = false;
      final ticking = Future(() async {
        while (!isDone) {
          watch.reset();
          await Future<void>.delayed(const Duration(milliseconds: 1));
          if (watch.elapsed > longest) longest = watch.elapsed;
        }
      });
      await library.importFiles(paths);
      isDone = true;
      await ticking;
      expect(library.books, hasLength(200 * round));
      return longest;
    }

    // Test machines are shared, and one can pause for longer than this on its
    // own. An import that holds the interface does so every time.
    const most = Duration(milliseconds: 150);
    var shortest = await longestHold(1);
    for (var round = 2; round <= 3 && shortest >= most; round++) {
      final longest = await longestHold(round);
      if (longest < shortest) shortest = longest;
    }
    expect(shortest, lessThan(most));
  });

  test('stopping keeps what was added so far', () async {
    final paths = [
      for (var i = 0; i < 5; i++)
        write('$i.pdf', pdfFile(info: '/Title (Book $i)')),
    ];
    library.addListener(() {
      if (library.import?.done == 2) library.stopImport();
    });
    await library.importFiles(paths);
    expect(library.books, hasLength(2));
    expect(library.import!.isRunning, isFalse);
  });

  test('the pen stays as it was left, and is not synced', () async {
    await library.importFiles([write('a.pdf', pdfFile(info: '/Title (One)'))]);
    final book = library.books.single;
    int waiting() => database.db.select('SELECT 1 FROM sync_outbox').length;
    final before = waiting();
    expect(library.read(book)!.pen.color, PenColor.ink);
    library.read(book)!.onPen!(const Pen(color: PenColor.rose, width: 0.007));
    final pen = library.read(book)!.pen;
    expect((pen.color, pen.width), (PenColor.rose, 0.007));
    expect(waiting(), before);
  });

  test(
    'removing the file keeps the book, and importing brings it back',
    () async {
      final path = write('a.pdf', pdfFile(info: '/Title (One)'));
      await library.importFiles([path]);
      library.removeFile(library.books.single);
      expect(kept(), isEmpty);
      final book = library.books.single;
      expect((book.isOnDevice, book.isUploaded), (false, false));
      expect(
        (book.stateLabel, book.openLabel),
        ('file removed', 'import again'),
      );
      expect(library.read(book), isNull);
      // The upload still waits for the file.
      await library.importFiles([path]);
      expect(library.books.single.isOnDevice, isTrue);
      expect(kept(), hasLength(1));

      // Once it is uploaded, it can come from there.
      database.db.execute('DELETE FROM sync_outbox');
      library.removeFile(library.refresh(library.books.single.id)!);
      expect(library.books.single.stateLabel, 'in OneDrive');
    },
  );

  test('deleting a book deletes its file and leaves the others', () async {
    await library.importFiles([
      write('a.pdf', pdfFile(info: '/Title (One)')),
      write('b.pdf', pdfFile(info: '/Title (Two)')),
    ]);
    library.delete(library.books.first);
    expect(library.books.single.title, 'Two');
    expect(kept(), hasLength(1));
    expect(File('${source.path}/a.pdf').existsSync(), isTrue);
    expect(library.search('one'), isEmpty);
  });

  test('the file comes back when the deletion cannot be stored', () async {
    await library.importFiles([write('a.pdf', pdfFile(info: '/Title (One)'))]);
    database.db.execute('DROP TABLE tombstones');
    expect(() => library.delete(library.books.single), throwsException);
    expect(library.books, hasLength(1));
    expect(kept().single.uri.path, endsWith('/file.pdf'));
  });
}
