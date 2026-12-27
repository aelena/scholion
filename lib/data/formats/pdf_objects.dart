import 'dart:math' as math;
import 'dart:typed_data';

import 'book_inspection.dart';

class PdfName {
  const PdfName(this.name);
  final String name;
}

class PdfString {
  const PdfString(this.bytes);
  final Uint8List bytes;
}

class PdfRef {
  const PdfRef(this.number);
  final int number;
}

/// Finds objects inside a PDF: just enough to read its title, authors and page
/// count, and to tell whether it is whole. Drawing pages is the reader's job.
///
/// Objects are Dart values: dictionaries are maps with plain string keys,
/// arrays are lists, and names, strings and references have their own classes.
class PdfObjects {
  PdfObjects._(this._file);

  /// Throws a [BookException] when the file holds no way to its pages.
  factory PdfObjects.open(FileBytes file) {
    final pdf = PdfObjects._(file);
    try {
      pdf._readTables();
      // The contents list of an encrypted file may be unreadable from here.
      if (pdf.trailer['Encrypt'] != null) return pdf;
      final root = pdf.resolve(pdf.trailer['Root']);
      if (root is Map && pdf.resolve(root['Pages']) is Map) return pdf;
    } on Exception {
      // Fall through to the search below.
    } on Error {
      // Such as a RangeError from an offset that points outside the file.
    }
    final repaired = PdfObjects._(file);
    if (!repaired._searchForObjects()) {
      throw const BookException(BookProblem.damaged);
    }
    return repaired;
  }

  static const _limit = 64 << 20;

  final FileBytes _file;
  final Map<String, Object?> trailer = {};

  /// Looks up where an object is. Newer tables come first.
  final List<_Place? Function(int number)> _tables = [];
  final _packed = <int, (Uint8List, List<int>)>{};
  int _depth = 0;

  Object? resolve(Object? value) {
    if (value is! PdfRef) return value;
    return _guarded(() {
      for (final table in _tables) {
        final place = table(value.number);
        if (place == null) continue;
        return switch (place) {
          _At(:final offset) => _objectAt(offset, value.number).$1,
          _Packed(:final container) => _unpack(container, value.number),
        };
      }
      return null;
    });
  }

  /// The unpacked content of a stream object.
  Uint8List? streamData(Object? ref) {
    if (ref is! PdfRef) return null;
    for (final table in _tables) {
      if (table(ref.number) case _At(:final offset)) {
        return _streamAt(offset, ref.number).$2;
      }
    }
    return null;
  }

  /// Files can hold references that lead back to themselves.
  T _guarded<T>(T Function() read) {
    if (_depth > 20) throw const FormatException('Too deep');
    _depth++;
    try {
      return read();
    } finally {
      _depth--;
    }
  }

  // Tables ------------------------------------------------------------------

  void _readTables() {
    const tailSize = 4096;
    final tailStart = math.max(0, _file.length - tailSize);
    final tail = _file.read(tailStart, tailSize);
    var at = -1;
    for (var i = indexOfAscii(tail, 'startxref'); i >= 0;) {
      at = i;
      i = indexOfAscii(tail, 'startxref', i + 1);
    }
    if (at < 0) throw const FormatException('No startxref');
    final first = PdfParser(tail, at + 9).parse();

    final pending = <Object?>[first];
    final seen = <int>{};
    while (pending.isNotEmpty) {
      final offset = pending.removeAt(0);
      if (offset is! int || !seen.add(offset)) continue;
      final isTable = indexOfAscii(_file.read(offset, 16), 'xref') >= 0;
      final dictionary = isTable ? _readTable(offset) : _readStream(offset);
      for (final MapEntry(:key, :value) in dictionary.entries) {
        trailer.putIfAbsent(key, () => value);
      }
      pending
        ..add(dictionary['XRefStm'])
        ..add(dictionary['Prev']);
    }
  }

  /// The classic table: sections of 20-byte lines, looked up in place.
  Map<String, Object?> _readTable(int offset) {
    var at = offset + indexOfAscii(_file.read(offset, 16), 'xref') + 4;
    while (true) {
      final head = _file.read(at, 64);
      final parser = PdfParser(head, 0)..skipSpace();
      if (indexOfAscii(head, 'trailer', parser.at) == parser.at) {
        return _dictionary(_parseAt(at + parser.at + 7).$1);
      }
      final (start, count) = (parser.number(), parser.number());
      parser.skipSpace();
      final lines = at + parser.at;
      _tables.add((number) {
        if (number < start || number >= start + count) return null;
        final line = String.fromCharCodes(
          _file.read(lines + (number - start) * 20, 18),
        );
        return line.endsWith('n')
            ? _At(int.parse(line.substring(0, 10)))
            : null;
      });
      at = lines + count * 20;
    }
  }

  /// The newer kind of table: a compressed stream of numbers.
  Map<String, Object?> _readStream(int offset) {
    final (dictionary, data) = _streamAt(offset, null);
    final widths = (dictionary['W'] as List).cast<int>();
    final line = widths[0] + widths[1] + widths[2];
    final index =
        (dictionary['Index'] as List?)?.cast<int>() ??
        [0, dictionary['Size'] as int];
    int field(int at, int width) {
      var value = 0;
      for (var i = 0; i < width; i++) {
        value = value << 8 | data[at + i];
      }
      return value;
    }

    _tables.add((number) {
      var before = 0;
      for (var i = 0; i + 1 < index.length; i += 2) {
        if (number >= index[i] && number < index[i] + index[i + 1]) {
          final at = (before + number - index[i]) * line;
          final type = widths[0] == 0 ? 1 : field(at, widths[0]);
          final value = field(at + widths[0], widths[1]);
          return switch (type) {
            1 => _At(value),
            2 => _Packed(value),
            _ => null,
          };
        }
        before += index[i + 1];
      }
      return null;
    });
    return dictionary;
  }

  // Objects -----------------------------------------------------------------

  /// Parses the value at [offset], reading more of the file as needed. Returns
  /// it with the position just after it.
  (Object?, int) _parseAt(int offset, {int? number}) {
    for (var size = 4096; ; size *= 8) {
      final bytes = _file.read(offset, size);
      final isWhole = bytes.length < size;
      final parser = PdfParser(bytes, 0, isWhole: isWhole);
      try {
        if (number != null) {
          if (parser.number() != number) throw const FormatException('Moved');
          parser.number();
          parser.keyword('obj');
        }
        return (parser.parse(), offset + parser.at);
      } on _NeedsMore {
        if (isWhole || size > _limit) throw const FormatException('Cut off');
      }
    }
  }

  (Object?, int) _objectAt(int offset, int number) =>
      _parseAt(offset, number: number);

  (Map<String, Object?>, Uint8List) _streamAt(int offset, int? number) {
    var start = offset;
    var expected = number;
    if (expected == null) {
      final head = PdfParser(_file.read(offset, 64), 0);
      expected = head.number();
    }
    final (value, end) = _objectAt(start, expected);
    final dictionary = _dictionary(value);
    final head = _file.read(end, 64);
    final parser = PdfParser(head, 0)..keyword('stream');
    if (head[parser.at] == 0x0d) parser.at++;
    if (head[parser.at] == 0x0a) parser.at++;
    start = end + parser.at;

    final length = _guarded(() => resolve(dictionary['Length']));
    if (length is! int || length < 0 || length > _limit) {
      throw const FormatException('Bad length');
    }
    var data = _file.readExactly(start, length);
    final filter = switch (dictionary['Filter']) {
      [final only] => only,
      final other => other,
    };
    if (filter is PdfName && filter.name == 'FlateDecode') {
      data = inflate(data, limit: _limit);
      final parameters = switch (dictionary['DecodeParms']) {
        [final only] => only,
        final other => other,
      };
      if (parameters is Map) data = _undoPredictor(data, parameters);
    } else if (filter != null) {
      throw const FormatException('Unknown filter');
    }
    return (dictionary, data);
  }

  /// Tables are stored as differences between neighbouring lines, as in PNG.
  static Uint8List _undoPredictor(Uint8List data, Map<dynamic, dynamic> how) {
    if ((how['Predictor'] as int? ?? 1) < 10) return data;
    final columns = how['Columns'] as int? ?? 1;
    if (columns < 1) throw const FormatException('Bad columns');
    final lines = data.length ~/ (columns + 1);
    final out = Uint8List(lines * columns);
    for (var line = 0; line < lines; line++) {
      final from = line * (columns + 1);
      final to = line * columns;
      for (var i = 0; i < columns; i++) {
        final left = i == 0 ? 0 : out[to + i - 1];
        final up = line == 0 ? 0 : out[to + i - columns];
        final corner = i == 0 || line == 0 ? 0 : out[to + i - columns - 1];
        final guess = switch (data[from]) {
          1 => left,
          2 => up,
          3 => (left + up) ~/ 2,
          4 => _paeth(left, up, corner),
          _ => 0,
        };
        out[to + i] = data[from + 1 + i] + guess;
      }
    }
    return out;
  }

  static int _paeth(int left, int up, int corner) {
    final guess = left + up - corner;
    final (a, b, c) = (
      (guess - left).abs(),
      (guess - up).abs(),
      (guess - corner).abs(),
    );
    if (a <= b && a <= c) return left;
    return b <= c ? up : corner;
  }

  /// Finds an object stored together with others in one compressed stream.
  Object? _unpack(int container, int number) {
    final (bytes, places) = _packed[container] ??= () {
      final place = _tables.map((table) => table(container)).nonNulls.first;
      if (place is! _At) throw const FormatException('Nested containers');
      final (dictionary, data) = _streamAt(place.offset, container);
      final first = dictionary['First'] as int;
      final header = PdfParser(data, 0);
      return (
        data,
        [
          for (var i = 0; i < (dictionary['N'] as int) * 2; i++)
            header.number() + (i.isOdd ? first : 0),
        ],
      );
    }();
    for (var i = 0; i + 1 < places.length; i += 2) {
      if (places[i] == number) return PdfParser(bytes, places[i + 1]).parse();
    }
    return null;
  }

  // Repair ------------------------------------------------------------------

  /// For a file whose tables are missing or wrong: walks through all of it and
  /// notes where each object starts. Returns whether the root of the document
  /// is still there. Without it no reader can open the file.
  bool _searchForObjects() {
    final offsets = <int, int>{};
    final containers = <int>{};
    final trailers = <int>[];
    var hasRoot = false;
    var current = -1;

    const chunk = 1 << 20;
    const overlap = 32;
    for (var base = 0; base < _file.length; base += chunk) {
      final bytes = _file.read(math.max(0, base - overlap), chunk + overlap);
      final shift = math.max(0, base - overlap);
      bool isAt(int i, String word) {
        if (i + word.length > bytes.length) return false;
        for (var j = 0; j < word.length; j++) {
          if (bytes[i + j] != word.codeUnitAt(j)) return false;
        }
        return true;
      }

      for (var i = 0; i < bytes.length; i++) {
        switch (bytes[i]) {
          case 0x6f when isAt(i, 'obj'): // o
            final start = _headerStart(bytes, i);
            if (start == null) continue;
            current = PdfParser(bytes, start).number();
            offsets[current] = shift + start;
          case 0x74 when isAt(i, 'trailer'): // t
            trailers.add(shift + i + 7);
          case 0x2f when isAt(i, '/Catalog'): // slash
            hasRoot = true;
            trailer.putIfAbsent('Root', () => PdfRef(current));
          case 0x2f when isAt(i, '/ObjStm'):
            containers.add(current);
        }
      }
    }
    _tables.add((number) {
      final offset = offsets[number];
      return offset == null ? null : _At(offset);
    });
    for (final at in trailers.reversed) {
      try {
        _dictionary(_parseAt(at).$1).forEach((key, value) {
          trailer.putIfAbsent(key, () => value);
        });
      } on Exception {
        // One of several, and any of them will do.
      }
    }
    return hasRoot || containers.any(_holdsRoot);
  }

  bool _holdsRoot(int container) {
    try {
      final data = streamData(PdfRef(container));
      return data != null && indexOfAscii(data, '/Catalog') >= 0;
    } on Exception {
      return false;
    } on Error {
      return false;
    }
  }

  /// Where `12 0 obj` begins, given the position of `obj`.
  static int? _headerStart(Uint8List bytes, int obj) {
    var at = obj - 1;
    bool isDigit(int i) => i >= 0 && bytes[i] >= 0x30 && bytes[i] <= 0x39;
    bool isSpace(int i) => i >= 0 && PdfParser.isSpace(bytes[i]);
    for (var part = 0; part < 2; part++) {
      if (!isSpace(at)) return null;
      while (isSpace(at)) {
        at--;
      }
      if (!isDigit(at)) return null;
      while (isDigit(at)) {
        at--;
      }
    }
    return at + 1;
  }

  static Map<String, Object?> _dictionary(Object? value) =>
      value is Map<String, Object?>
      ? value
      : throw const FormatException('Not a dictionary');
}

sealed class _Place {
  const _Place();
}

class _At extends _Place {
  const _At(this.offset);
  final int offset;
}

class _Packed extends _Place {
  const _Packed(this.container);
  final int container;
}

/// The bytes at hand end inside a value.
class _NeedsMore implements Exception {
  const _NeedsMore();
}

/// Reads PDF syntax from [_bytes], starting at [at].
class PdfParser {
  PdfParser(this._bytes, this.at, {this.isWhole = true});

  final Uint8List _bytes;

  /// Whether nothing follows [_bytes] in the file.
  final bool isWhole;
  int at;

  static bool isSpace(int byte) =>
      byte == 0x20 || (byte >= 0x09 && byte <= 0x0d) || byte == 0;

  static bool _isDelimiter(int byte) =>
      isSpace(byte) || '()<>[]{}/%'.codeUnits.contains(byte);

  int get _byte => at < _bytes.length ? _bytes[at] : throw const _NeedsMore();

  void skipSpace() {
    while (at < _bytes.length) {
      if (_bytes[at] == 0x25) {
        // A comment runs to the end of its line.
        while (at < _bytes.length && _bytes[at] != 0x0a && _bytes[at] != 0x0d) {
          at++;
        }
      } else if (isSpace(_bytes[at])) {
        at++;
      } else {
        return;
      }
    }
  }

  String _word() {
    final start = at;
    while (at < _bytes.length && !_isDelimiter(_bytes[at])) {
      at++;
    }
    if (at == _bytes.length && !isWhole) throw const _NeedsMore();
    return String.fromCharCodes(_bytes, start, at);
  }

  int number() {
    skipSpace();
    return int.parse(_word());
  }

  void keyword(String expected) {
    skipSpace();
    if (at + expected.length > _bytes.length) throw const _NeedsMore();
    if (indexOfAscii(
          Uint8List.sublistView(_bytes, at, at + expected.length),
          expected,
        ) !=
        0) {
      throw FormatException('Expected $expected');
    }
    at += expected.length;
  }

  Object? parse([int depth = 0]) {
    // Deeply nested input would otherwise exhaust the stack.
    if (depth > 50) throw const FormatException('Too deep');
    skipSpace();
    switch (_byte) {
      case 0x2f: // slash
        at++;
        return PdfName(
          _word().replaceAllMapped(
            RegExp('#([0-9a-fA-F]{2})'),
            (hex) => String.fromCharCode(int.parse(hex[1]!, radix: 16)),
          ),
        );
      case 0x28: // (
        return _string();
      case 0x5b: // [
        at++;
        final list = <Object?>[];
        while (true) {
          skipSpace();
          if (_byte == 0x5d) {
            at++;
            return list;
          }
          list.add(parse(depth + 1));
        }
      case 0x3c: // <
        at++;
        if (_byte != 0x3c) return _hexString();
        at++;
        final map = <String, Object?>{};
        while (true) {
          skipSpace();
          if (_byte == 0x3e) {
            at += 2;
            return map;
          }
          final key = parse(depth + 1);
          if (key is! PdfName) throw const FormatException('Bad key');
          map[key.name] = parse(depth + 1);
        }
    }
    final word = _word();
    switch (word) {
      case 'true':
        return true;
      case 'false':
        return false;
      case 'null':
        return null;
    }
    final value = num.tryParse(word);
    if (value == null) throw FormatException('Unexpected $word');
    return value is int && value >= 0 ? _reference(value) ?? value : value;
  }

  /// `12 0 R`, once the 12 has been read.
  PdfRef? _reference(int number) {
    final start = at;
    skipSpace();
    final digits = at;
    while (at < _bytes.length && _bytes[at] >= 0x30 && _bytes[at] <= 0x39) {
      at++;
    }
    if (at > digits) {
      skipSpace();
      if (at < _bytes.length && _bytes[at] == 0x52) {
        at++;
        return PdfRef(number);
      }
    }
    if (at >= _bytes.length && !isWhole) throw const _NeedsMore();
    at = start;
    return null;
  }

  PdfString _string() {
    at++;
    final out = BytesBuilder();
    for (var open = 1; ;) {
      final byte = _byte;
      at++;
      switch (byte) {
        case 0x28:
          open++;
        case 0x29:
          if (--open == 0) return PdfString(out.takeBytes());
        case 0x5c: // backslash
          final escaped = _byte;
          at++;
          if (escaped >= 0x30 && escaped <= 0x37) {
            var code = escaped - 0x30;
            for (var i = 0; i < 2 && _byte >= 0x30 && _byte <= 0x37; i++) {
              code = code * 8 + _byte - 0x30;
              at++;
            }
            out.addByte(code & 0xff);
          } else if (escaped == 0x0d) {
            if (_byte == 0x0a) at++;
          } else if (escaped != 0x0a) {
            out.addByte(switch (escaped) {
              0x6e => 0x0a, // n
              0x72 => 0x0d, // r
              0x74 => 0x09, // t
              0x62 => 0x08, // b
              0x66 => 0x0c, // f
              _ => escaped,
            });
          }
          continue;
      }
      out.addByte(byte);
    }
  }

  PdfString _hexString() {
    final digits = StringBuffer();
    while (_byte != 0x3e) {
      if (!isSpace(_byte)) digits.writeCharCode(_byte);
      at++;
    }
    at++;
    if (digits.length.isOdd) digits.write('0');
    final text = '$digits';
    return PdfString(
      Uint8List.fromList([
        for (var i = 0; i < text.length; i += 2)
          int.parse(text.substring(i, i + 2), radix: 16),
      ]),
    );
  }
}
