import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/formats/book_inspection.dart';

import 'sample_files.dart';

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('scholion'));
  tearDown(() => folder.deleteSync(recursive: true));

  (BookFormat, BookMetadata) inspect(List<int> bytes) {
    final file = File('${folder.path}/book')..writeAsBytesSync(bytes);
    final input = file.openSync();
    try {
      return inspectBook(input);
    } finally {
      input.closeSync();
    }
  }

  Matcher refuses(BookProblem problem) => throwsA(
    isA<BookException>().having((it) => it.problem, 'problem', problem),
  );

  group('PDF', () {
    test('title, authors and page count', () {
      final (format, book) = inspect(
        pdfFile(info: r'/Title (Essays \(1625\)) /Author (A. One; B. Two)'),
      );
      expect(format, BookFormat.pdf);
      expect(book.title, 'Essays (1625)');
      expect(book.authors, ['A. One', 'B. Two']);
      expect(book.pageCount, 7);
      expect(book.year, isNull);
    });

    test('text in UTF-16 and in the PDF encoding', () {
      expect(
        inspect(pdfFile(info: '/Title <FEFF00C9007400680069>')).$2.title,
        'Éthi',
      );
      expect(
        inspect(pdfFile(info: r'/Title (\215a\216 \205 \351)')).$2.title,
        '“a” – é',
      );
    });

    test('compressed objects and tables', () {
      final book = inspect(compressedPdfFile(title: 'Packed')).$2;
      expect(book.title, 'Packed');
      expect(book.pageCount, 321);
    });

    test('XMP fills in what the Info dictionary lacks', () {
      const xmp =
          '<?xpacket begin="" id="x"?><x:xmpmeta xmlns:x="adobe:ns:meta/" '
          'xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#" '
          'xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title><rdf:Alt>'
          '<rdf:li>From XMP</rdf:li></rdf:Alt></dc:title><dc:creator><rdf:Seq>'
          '<rdf:li>One, A.</rdf:li><rdf:li>Two</rdf:li></rdf:Seq></dc:creator>'
          '</x:xmpmeta><?xpacket end="w"?>';
      final book = inspect(
        pdfFile(info: '/Title (Microsoft Word - draft3.doc)', xmp: xmp),
      ).$2;
      expect(book.title, 'From XMP');
      expect(book.authors, ['One, A.', 'Two']);
    });

    test('a title left behind by software counts as none', () {
      for (final title in [
        'untitled',
        'Microsoft Word - a',
        'file:///C:/a.html',
        'x.indd',
        ' ',
      ]) {
        expect(inspect(pdfFile(info: '/Title ($title)')).$2.title, isNull);
      }
    });

    test('scrambled text of an encrypted file is not shown', () {
      final book = inspect(
        pdfFile(info: '/Title (xyz)', extra: '/Encrypt 3 0 R'),
      ).$2;
      expect(book.title, isNull);
      expect(book.pageCount, 7);
    });

    test('a wrong table is worked around', () {
      final text = latin1.decode(pdfFile(info: '/Title (Found)'));
      final moved = text.replaceFirst('%PDF-1.4\n', '%PDF-1.4\n% more\n');
      final book = inspect(latin1.encode(moved)).$2;
      expect(book.title, 'Found');
      expect(book.pageCount, 7);
    });

    test('a file cut off before its contents list is damaged', () {
      final whole = compressedPdfFile(title: 'x');
      expect(() => inspect(whole.sublist(0, 60)), refuses(BookProblem.damaged));
      expect(
        () => inspect(ascii.encode('%PDF-1.4\n1 0 obj\n<< /Type /Page >>')),
        refuses(BookProblem.damaged),
      );
    });

    test('references in a circle end', () {
      final text = latin1
          .decode(pdfFile())
          .replaceFirst('/Count 7', '/Count 2 0 R');
      expect(inspect(latin1.encode(text)).$2.pageCount, isNull);
    });
  });

  group('EPUB', () {
    test('main title, writers, publication year and series', () {
      final (format, book) = inspect(
        epubFile(
          '<dc:title id="s">A subtitle</dc:title><dc:title id="t">Emma</dc:title>'
          '<meta refines="#t" property="title-type">main</meta>'
          '<dc:creator opf:role="aut">Jane Austen</dc:creator>'
          '<dc:creator opf:role="trl">Someone Else</dc:creator>'
          '<dc:date opf:event="modification">2020-01-01</dc:date>'
          '<dc:date opf:event="publication">1815-12</dc:date>'
          '<meta name="calibre:series" content="Novels"/>',
        ),
      );
      expect(format, BookFormat.epub);
      expect(book.title, 'Emma');
      expect(book.authors, ['Jane Austen']);
      expect(book.year, 1815);
      expect(book.series, 'Novels');
    });

    test('a date nobody knew is left out', () {
      final book = inspect(epubFile('<dc:date>0101-01-01</dc:date>')).$2;
      expect(book.year, isNull);
      expect(book.title, isNull);
    });

    test('copy protection is told apart from scrambled fonts', () {
      String encryption(String algorithm) =>
          '<encryption xmlns:enc="http://www.w3.org/2001/04/xmlenc#">'
          '<enc:EncryptionMethod Algorithm="$algorithm"/></encryption>';
      inspect(
        epubFile(
          '',
          encryption: encryption('http://www.idpf.org/2008/embedding'),
        ),
      );
      expect(
        () => inspect(
          epubFile(
            '',
            encryption: encryption(
              'http://www.w3.org/2001/04/xmlenc#aes128-cbc',
            ),
          ),
        ),
        refuses(BookProblem.protected),
      );
    });

    test('other zip files and broken ones are refused', () {
      expect(
        () => inspect(zipFile({'word/document.xml': '<a/>'})),
        refuses(BookProblem.notABook),
      );
      final whole = epubFile('<dc:title>x</dc:title>');
      expect(
        () => inspect(whole.sublist(0, whole.length ~/ 2)),
        refuses(BookProblem.damaged),
      );
    });

    test('an entry that unpacks to an enormous size is refused', () {
      final entries = epubEntries('<dc:title>${' ' * (20 << 20)}</dc:title>');
      expect(() => inspect(zipFile(entries)), refuses(BookProblem.damaged));
    });
  });

  group('MOBI and AZW3', () {
    test('are told apart by version', () {
      final (format, book) = inspect(mobiFile(title: 'Título', author: 'B'));
      expect(format, BookFormat.mobi);
      expect(
        (book.title, book.authors.single, book.year),
        ('Título', 'B', 1999),
      );
      expect(inspect(mobiFile(title: 'x', version: 8)).$1, BookFormat.azw3);
      expect(inspect(mobiFile(title: '')).$2.title, 'Full name');
      expect(
        inspect(mobiFile(title: '', author: 'Unknown')).$2.authors,
        isEmpty,
      );
    });

    test('protected and cut-off files are refused', () {
      final whole = mobiFile(title: 'x');
      expect(
        () => inspect(mobiFile(title: 'x', protection: 2)),
        refuses(BookProblem.protected),
      );
      expect(
        () => inspect(whole.sublist(0, whole.length - 3)),
        refuses(BookProblem.damaged),
      );
    });
  });

  test('anything else is not a book', () {
    expect(() => inspect(utf8.encode('Hello')), refuses(BookProblem.notABook));
    expect(() => inspect(const []), refuses(BookProblem.damaged));
  });

  test('random damage never hangs or runs out of memory', () {
    final random = Random(1);
    for (final sample in [
      pdfFile(info: '/Title (x)', xmp: '<a/>'),
      compressedPdfFile(title: 'x'),
      epubFile('<dc:title>x</dc:title>'),
      mobiFile(title: 'x'),
    ]) {
      for (var i = 0; i < 400; i++) {
        final bytes = Uint8List.fromList(sample);
        for (var j = 0; j < 4; j++) {
          bytes[random.nextInt(bytes.length)] = random.nextInt(256);
        }
        try {
          inspect(bytes);
        } on BookException {
          // Expected for most of them.
        } on Exception {
          // The import treats any other failure as a damaged file.
        } on RangeError {
          // Likewise.
        } on TypeError {
          // Likewise.
        }
      }
    }
  });
}
