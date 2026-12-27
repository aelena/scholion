import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import 'book_inspection.dart';
import 'epub_metadata.dart' show decodeUtf16;
import 'pdf_objects.dart';

/// Reads the title, authors and page count. A PDF carries no publication year,
/// only the day the file was made.
BookMetadata readPdfMetadata(FileBytes file) {
  final pdf = PdfObjects.open(file);
  final root = _attempt(() => pdf.resolve(pdf.trailer['Root']));
  final pages = root is Map ? _attempt(() => pdf.resolve(root['Pages'])) : null;
  final count = pages is Map
      ? _attempt(() => pdf.resolve(pages['Count']))
      : null;
  final pageCount = count is int && count > 0 ? count : null;

  // Text in an encrypted file is scrambled, though the file may open fine.
  if (pdf.trailer['Encrypt'] != null) return BookMetadata(pageCount: pageCount);

  String? title;
  var authors = <String>[];
  final info = _attempt(() => pdf.resolve(pdf.trailer['Info']));
  if (info is Map) {
    title = _realTitle(_text(_attempt(() => pdf.resolve(info['Title']))));
    authors = splitAuthors(_text(_attempt(() => pdf.resolve(info['Author']))));
  }
  if ((title == null || authors.isEmpty) && root is Map) {
    final xmp = _attempt(() => pdf.streamData(root['Metadata']));
    final document = xmp == null
        ? null
        : _attempt(() => XmlDocument.parse(_xmpText(xmp)));
    if (document != null) {
      title ??= _realTitle(_items(document, 'title').firstOrNull);
      if (authors.isEmpty) {
        authors = [
          for (final name in _items(document, 'creator')) ...splitAuthors(name),
        ];
      }
    }
  }
  return BookMetadata(title: title, authors: authors, pageCount: pageCount);
}

/// Metadata is a convenience, so a broken part of it is only missing.
T? _attempt<T>(T? Function() read) {
  try {
    return read();
  } on Exception {
    return null;
  } on Error {
    // Such as a RangeError from a length that points outside the file.
    return null;
  }
}

/// Null for the names that word processors and scanners leave behind.
String? _realTitle(String? title) {
  final text = cleanText(title);
  if (text == null) return null;
  final isLeftover = RegExp(
    r'^(untitled.*|microsoft word - .*|file:.*|.*\.(docx?|indd|tex|dvi|qxd|pdf|rtf))$',
    caseSensitive: false,
  ).hasMatch(text);
  return isLeftover ? null : text;
}

String _xmpText(Uint8List bytes) =>
    utf8.decode(bytes, allowMalformed: true).replaceFirst('\uFEFF', '').trim();

/// The entries of an XMP list such as `<dc:creator><rdf:Seq><rdf:li>`.
Iterable<String> _items(XmlDocument document, String name) => document
    .descendantElements
    .where((it) => it.name.local == name && it.name.prefix == 'dc')
    .expand((it) => it.descendantElements)
    .where((it) => it.name.local == 'li')
    .map((it) => it.innerText);

String? _text(Object? value) {
  if (value is! PdfString) return null;
  final bytes = value.bytes;
  if (bytes.length > 1) {
    final mark = (bytes[0], bytes[1]);
    if (mark == (0xfe, 0xff) || mark == (0xff, 0xfe)) return decodeUtf16(bytes);
    if (mark == (0xef, 0xbb)) return utf8.decode(bytes, allowMalformed: true);
  }
  // PDFDocEncoding, which matches Latin-1 outside 0x80 to 0xa0.
  const high = '•†‡…—–ƒ⁄‹›−‰„“”‘’‚™ﬁﬂŁŒŠŸŽıłœšž\u009f€';
  return String.fromCharCodes([
    for (final byte in bytes)
      byte >= 0x80 && byte <= 0xa0 ? high.codeUnitAt(byte - 0x80) : byte,
  ]);
}
