import 'dart:convert';
import 'dart:typed_data';

import 'book_inspection.dart';

/// Reads single entries from a zip file, which is what an EPUB is.
class ZipReader {
  ZipReader(this._file) {
    // The directory is found from the end, behind a comment of up to 64 KB.
    final tailStart = _file.length > 65557 ? _file.length - 65557 : 0;
    final tail = _file.read(tailStart, 65557);
    var end = -1;
    for (var at = indexOfAscii(tail, 'PK\x05\x06'); at >= 0;) {
      end = at;
      at = indexOfAscii(tail, 'PK\x05\x06', at + 1);
    }
    if (end < 0 || end + 22 > tail.length) {
      throw const BookException(BookProblem.damaged);
    }
    final footer = ByteData.sublistView(tail, end);
    final size = footer.getUint32(12, Endian.little);
    final start = footer.getUint32(16, Endian.little);
    final bytes = _file.readExactly(start, size);
    final data = ByteData.sublistView(bytes);
    for (var at = 0; at + 46 <= bytes.length;) {
      if (data.getUint32(at, Endian.little) != 0x02014b50) break;
      final nameEnd = at + 46 + data.getUint16(at + 28, Endian.little);
      if (nameEnd > bytes.length) break;
      _entries[utf8.decode(
        Uint8List.sublistView(bytes, at + 46, nameEnd),
        allowMalformed: true,
      )] = (
        method: data.getUint16(at + 10, Endian.little),
        size: data.getUint32(at + 20, Endian.little),
        offset: data.getUint32(at + 42, Endian.little),
      );
      at =
          nameEnd +
          data.getUint16(at + 30, Endian.little) +
          data.getUint16(at + 32, Endian.little);
    }
  }

  final FileBytes _file;
  final _entries = <String, ({int method, int size, int offset})>{};

  /// The unpacked entry, or null when there is none called [name].
  Uint8List? read(String name, {int limit = 8 << 20}) {
    final entry = _entries[name];
    if (entry == null) return null;
    if (entry.size > limit) throw const BookException(BookProblem.damaged);
    final header = ByteData.sublistView(_file.readExactly(entry.offset, 30));
    final start =
        entry.offset +
        30 +
        header.getUint16(26, Endian.little) +
        header.getUint16(28, Endian.little);
    final data = _file.readExactly(start, entry.size);
    return switch (entry.method) {
      0 => data,
      8 => inflate(data, raw: true, limit: limit),
      _ => throw const BookException(BookProblem.damaged),
    };
  }
}
