import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import 'book_inspection.dart';
import 'zip_reader.dart';

BookMetadata readEpubMetadata(FileBytes file) {
  final zip = ZipReader(file);
  final container = _parse(zip.read('META-INF/container.xml'));
  // Any other zip file, such as a Word document.
  if (container == null) throw const BookException(BookProblem.notABook);
  _refuseProtected(_parse(zip.read('META-INF/encryption.xml')));

  final path = _named(
    container,
    'rootfile',
  ).firstOrNull?.getAttribute('full-path');
  final bytes = path == null ? null : zip.read(Uri.decodeFull(path));
  if (bytes == null) throw const BookException(BookProblem.damaged);
  final package = _parse(bytes);
  if (package == null) throw const BookException(BookProblem.damaged);

  final metas = _named(package, 'meta').toList();
  // EPUB 3 says things about an element in separate elements.
  String? refined(XmlElement element, String property) {
    final id = element.getAttribute('id');
    if (id == null) return null;
    return metas
        .where(
          (meta) =>
              meta.getAttribute('refines') == '#$id' &&
              meta.getAttribute('property') == property,
        )
        .firstOrNull
        ?.innerText
        .trim();
  }

  String? attribute(XmlElement element, String name) => element.attributes
      .where((attribute) => attribute.name.local == name)
      .firstOrNull
      ?.value;

  final titles = _named(package, 'title').toList();
  final title =
      titles.where((it) => refined(it, 'title-type') == 'main').firstOrNull ??
      titles.firstOrNull;

  final creators = _named(package, 'creator').toList();
  final writers = creators.where((creator) {
    final role = attribute(creator, 'role') ?? refined(creator, 'role');
    return role == null || role == 'aut';
  }).toList();

  final dates = _named(package, 'date').toList();
  final date =
      dates
          .where((it) => attribute(it, 'event') == 'publication')
          .firstOrNull ??
      dates.where((it) => attribute(it, 'event') == null).firstOrNull;

  final series =
      metas
          .where((meta) => meta.getAttribute('name') == 'calibre:series')
          .firstOrNull
          ?.getAttribute('content') ??
      metas
          .where((it) => it.getAttribute('property') == 'belongs-to-collection')
          .firstOrNull
          ?.innerText;

  return BookMetadata(
    title: cleanText(title?.innerText),
    authors: [
      for (final creator in writers.isEmpty ? creators : writers)
        ...splitAuthors(creator.innerText),
    ],
    year: yearIn(date?.innerText),
    series: cleanText(series),
  );
}

/// Fonts may be scrambled in an ordinary book. Anything else scrambled means
/// the shop's own app is needed to read it.
void _refuseProtected(XmlDocument? encryption) {
  if (encryption == null) return;
  const fonts = {
    'http://www.idpf.org/2008/embedding',
    'http://ns.adobe.com/pdf/enc#RC',
  };
  final methods = _named(encryption, 'EncryptionMethod');
  if (methods.any((it) => !fonts.contains(it.getAttribute('Algorithm')))) {
    throw const BookException(BookProblem.protected);
  }
}

Iterable<XmlElement> _named(XmlDocument document, String name) =>
    document.descendantElements.where((element) => element.name.local == name);

XmlDocument? _parse(Uint8List? bytes) {
  if (bytes == null) return null;
  final isUtf16 =
      bytes.length > 1 &&
      ((bytes[0] == 0xfe && bytes[1] == 0xff) ||
          (bytes[0] == 0xff && bytes[1] == 0xfe));
  final text = isUtf16
      ? decodeUtf16(bytes)
      : utf8.decode(bytes, allowMalformed: true);
  try {
    return XmlDocument.parse(text.replaceFirst('\uFEFF', ''));
  } on XmlException {
    throw const BookException(BookProblem.damaged);
  }
}

/// Decodes text that starts with a byte order mark.
String decodeUtf16(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final endian = bytes[0] == 0xfe ? Endian.big : Endian.little;
  return String.fromCharCodes([
    for (var i = 2; i + 1 < bytes.length; i += 2) data.getUint16(i, endian),
  ]);
}
