import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Small books built by hand, so each test shows what is in its file.

/// A PDF with a classic table. [info] is the content of its Info dictionary.
Uint8List pdfFile({String info = '', String? xmp, String extra = ''}) {
  final out = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[];
  void object(String body) {
    offsets.add(out.length);
    out.write('${offsets.length} 0 obj\n$body\nendobj\n');
  }

  final metadata = xmp == null ? '' : ' /Metadata 5 0 R';
  object('<< /Type /Catalog /Pages 2 0 R$metadata >>');
  object('<< /Type /Pages /Kids [3 0 R] /Count 7 >>');
  object('<< /Type /Page /Parent 2 0 R >>');
  object('<< $info >>');
  if (xmp != null) {
    object('<< /Length ${xmp.length} >>\nstream\n$xmp\nendstream');
  }
  final table = out.length;
  out.write('xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n');
  for (final offset in offsets) {
    out.write('${'$offset'.padLeft(10, '0')} 00000 n \n');
  }
  out.write(
    'trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R /Info 4 0 R $extra >>'
    '\nstartxref\n$table\n%%EOF\n',
  );
  return latin1.encode('$out');
}

/// A PDF whose objects and table are both compressed, as newer writers do.
/// The table uses the PNG "up" predictor.
Uint8List compressedPdfFile({required String title}) {
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [] /Count 321 >>',
    '<< /Title ($title) >>',
  ];
  final header = StringBuffer();
  final body = StringBuffer();
  for (final (index, object) in objects.indexed) {
    header.write('${index + 1} ${body.length} ');
    body.write('$object ');
  }
  final packed = zlib.encode(latin1.encode('$header$body'));
  final out = BytesBuilder()..add(latin1.encode('%PDF-1.5\n'));
  final container = out.length;
  out
    ..add(
      latin1.encode(
        '4 0 obj\n<< /Type /ObjStm /N 3 /First ${header.length} '
        '/Length ${packed.length} /Filter /FlateDecode >>\nstream\n',
      ),
    )
    ..add(packed)
    ..add(latin1.encode('\nendstream\nendobj\n'));
  final table = out.length;
  final rows = [
    [0, 0, 0, 0],
    [2, 0, 4, 0],
    [2, 0, 4, 1],
    [2, 0, 4, 2],
    [1, container >> 8, container & 0xff, 0],
    [1, table >> 8, table & 0xff, 0],
  ];
  final lines = zlib.encode([
    for (var i = 0; i < rows.length; i++) ...[
      2,
      for (var j = 0; j < 4; j++)
        (rows[i][j] - (i == 0 ? 0 : rows[i - 1][j])) & 0xff,
    ],
  ]);
  out
    ..add(
      latin1.encode(
        '5 0 obj\n<< /Type /XRef /Size 6 /W [1 2 1] /Root 1 0 R /Info 3 0 R '
        '/Filter /FlateDecode /DecodeParms << /Predictor 12 /Columns 4 >> '
        '/Length ${lines.length} >>\nstream\n',
      ),
    )
    ..add(lines)
    ..add(latin1.encode('\nendstream\nendobj\nstartxref\n$table\n%%EOF'));
  return out.takeBytes();
}

/// A zip file. Entries are compressed unless [isStored].
Uint8List zipFile(Map<String, String> entries, {bool isStored = false}) {
  final out = BytesBuilder();
  final directory = BytesBuilder();
  List<int> u16(int value) => [value & 0xff, value >> 8 & 0xff];
  List<int> u32(int value) => [...u16(value), ...u16(value >> 16)];
  for (final MapEntry(key: name, value: text) in entries.entries) {
    final plain = utf8.encode(text);
    final data = isStored ? plain : ZLibEncoder(raw: true).convert(plain);
    final shared = [
      ...u16(20), ...u16(0), ...u16(isStored ? 0 : 8), ...u32(0), //
      ...u32(_crc32(plain)), ...u32(data.length), ...u32(plain.length),
      ...u16(name.length), ...u16(0),
    ];
    directory.add([
      ...u32(0x02014b50), ...u16(20), ...shared, ...u16(0), ...u16(0), //
      ...u16(0), ...u32(0), ...u32(out.length), ...ascii.encode(name),
    ]);
    out.add([...u32(0x04034b50), ...shared, ...ascii.encode(name), ...data]);
  }
  final start = out.length;
  out
    ..add(directory.toBytes())
    ..add([
      ...u32(0x06054b50), ...u32(0), ...u16(entries.length), //
      ...u16(entries.length), ...u32(directory.length), ...u32(start),
      ...u16(0),
    ]);
  return out.takeBytes();
}

int _crc32(List<int> bytes) {
  var crc = 0xffffffff;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = crc.isOdd ? crc >> 1 ^ 0xedb88320 : crc >> 1;
    }
  }
  return crc ^ 0xffffffff;
}

Map<String, String> epubEntries(String metadata, {String? encryption}) => {
  'mimetype': 'application/epub+zip',
  'META-INF/container.xml':
      '<?xml version="1.0"?>'
      '<container xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
      '<rootfiles><rootfile full-path="OEBPS/book%20one.opf"/></rootfiles>'
      '</container>',
  'OEBPS/book one.opf':
      '<?xml version="1.0"?>'
      '<package xmlns="http://www.idpf.org/2007/opf" '
      'xmlns:opf="http://www.idpf.org/2007/opf" '
      'xmlns:dc="http://purl.org/dc/elements/1.1/">'
      '<metadata>$metadata</metadata></package>',
  'META-INF/encryption.xml': ?encryption,
};

Uint8List epubFile(String metadata, {String? encryption}) =>
    zipFile(epubEntries(metadata, encryption: encryption));

/// A MOBI file, or an AZW3 when [version] is 8.
Uint8List mobiFile({
  required String title,
  String author = 'A',
  int version = 6,
  int protection = 0,
}) {
  final fullName = utf8.encode('Full name');
  final records = [
    for (final (type, text) in [
      (100, author),
      (106, '1999-01-02'),
      (503, title),
    ])
      (type, utf8.encode(text)),
  ];
  final exth = BytesBuilder();
  void u32(BytesBuilder out, int value) =>
      out.add((ByteData(4)..setUint32(0, value)).buffer.asUint8List());
  for (final (type, text) in records) {
    u32(exth, type);
    u32(exth, text.length + 8);
    exth.add(text);
  }
  const headerLength = 232;
  final first = Uint8List(16 + headerLength + 12 + exth.length + 9);
  final data = ByteData.sublistView(first)
    ..setUint16(12, protection)
    ..setUint32(20, headerLength)
    ..setUint32(28, 65001)
    ..setUint32(36, version)
    ..setUint32(84, first.length - 9)
    ..setUint32(88, 9)
    ..setUint32(128, 0x40)
    ..setUint32(16 + headerLength + 4, 12 + exth.length)
    ..setUint32(16 + headerLength + 8, records.length);
  assert(data.lengthInBytes == first.length);
  first
    ..setAll(16, ascii.encode('MOBI'))
    ..setAll(16 + headerLength, ascii.encode('EXTH'))
    ..setAll(16 + headerLength + 12, exth.toBytes())
    ..setAll(first.length - 9, fullName);

  const start = 78 + 2 * 8;
  final head = Uint8List(start);
  ByteData.sublistView(head)
    ..setUint16(76, 2)
    ..setUint32(78, start)
    ..setUint32(86, start + first.length);
  head.setAll(60, ascii.encode('BOOKMOBI'));
  return Uint8List.fromList([...head, ...first, 1, 2, 3]);
}
