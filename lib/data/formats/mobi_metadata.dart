import 'dart:convert';
import 'dart:typed_data';

import '../book.dart';
import 'book_inspection.dart';

/// Reads MOBI and AZW3, which share a container and differ by version.
(BookFormat, BookMetadata) readMobiMetadata(FileBytes file) {
  final records = ByteData.sublistView(file.readExactly(76, 2)).getUint16(0);
  final table = ByteData.sublistView(file.readExactly(78, records * 8));
  if (records < 2) throw const BookException(BookProblem.damaged);
  final start = table.getUint32(0);
  final end = table.getUint32(8);
  // A cut-off download still lists the records it lost.
  if (end <= start || table.getUint32((records - 1) * 8) >= file.length) {
    throw const BookException(BookProblem.damaged);
  }

  final bytes = file.readExactly(start, end - start);
  final data = ByteData.sublistView(bytes);
  if (bytes.length < 132 || indexOfAscii(bytes, 'MOBI') != 16) {
    throw const BookException(BookProblem.damaged);
  }
  if (data.getUint16(12) != 0) throw const BookException(BookProblem.protected);

  final isUtf8 = data.getUint32(28) == 65001;
  String text(int from, int length) {
    if (from + length > bytes.length) return '';
    final part = Uint8List.sublistView(bytes, from, from + length);
    return isUtf8
        ? utf8.decode(part, allowMalformed: true)
        : decodeWindows1252(part);
  }

  final values = <int, List<String>>{};
  final exth = 16 + data.getUint32(20);
  if (data.getUint32(128) & 0x40 != 0 &&
      exth + 12 <= bytes.length &&
      indexOfAscii(bytes, 'EXTH', exth) == exth) {
    final count = data.getUint32(exth + 8);
    var at = exth + 12;
    for (var i = 0; i < count && at + 8 <= bytes.length; i++) {
      final length = data.getUint32(at + 4);
      if (length < 8) break;
      (values[data.getUint32(at)] ??= []).add(text(at + 8, length - 8));
      at += length;
    }
  }

  return (
    data.getUint32(36) >= 8 ? BookFormat.azw3 : BookFormat.mobi,
    BookMetadata(
      title:
          cleanText(values[503]?.first) ??
          cleanText(text(data.getUint32(84), data.getUint32(88))),
      authors: [
        for (final author in values[100] ?? []) ...splitAuthors(author),
      ],
      year: yearIn(values[106]?.first),
    ),
  );
}

/// Windows-1252, where 0x80 to 0x9f are printable.
String decodeWindows1252(Uint8List bytes) {
  const high = '€\u0081‚ƒ„…†‡ˆ‰Š‹Œ\u008dŽ\u008f\u0090‘’“”•–—˜™š›œ\u009džŸ';
  return String.fromCharCodes([
    for (final byte in bytes)
      byte >= 0x80 && byte < 0xa0 ? high.codeUnitAt(byte - 0x80) : byte,
  ]);
}
