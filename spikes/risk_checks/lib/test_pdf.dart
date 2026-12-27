import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// Writes the two test PDFs on the device, so no large file lives in the repo.
///
/// Pages are written straight to disk. Every scanned page gets its own copy of
/// the image, so no cache can cheat by sharing one between pages.
Future<File> writeTextPdf(File file, {int pages = 1000}) => _writePdf(file, pages, (n) {
  final rng = Random(n);
  final text = StringBuffer('BT /F1 11 Tf 14 TL 56 780 Td (Page $n) Tj T* T*\n');
  for (var line = 0; line < 50; line++) {
    final words = List.generate(13, (_) => _words[rng.nextInt(_words.length)]);
    text.write('(${words.join(' ')}) Tj T*\n');
  }
  text.write('ET');
  return (content: text.toString(), jpeg: null);
});

Future<File> writeScannedPdf(File file, List<Uint8List> scans, {int pages = 300}) =>
    _writePdf(file, pages, (n) => (content: 'q 595 0 0 842 0 0 cm /Im Do Q', jpeg: scans[n % scans.length]));

const _words = [
  'margin',
  'note',
  'reader',
  'scholar',
  'passage',
  'thread',
  'argument',
  'chapter',
  'evidence',
  'memory',
  'quiet',
  'paper',
  'ink',
  'question',
  'answer',
  'slow',
  'idea',
];

Future<File> _writePdf(File file, int pages, ({String content, Uint8List? jpeg}) Function(int number) page) async {
  final out = await file.open(mode: FileMode.write);
  final offsets = <int, int>{};
  var position = 0;
  Future<void> write(List<int> bytes) async {
    await out.writeFrom(bytes);
    position += bytes.length;
  }

  Future<void> object(int id, String head, [List<int>? stream]) async {
    offsets[id] = position;
    await write('$id 0 obj\n$head\n'.codeUnits);
    if (stream != null) {
      await write('stream\n'.codeUnits);
      await write(stream);
      await write('\nendstream\n'.codeUnits);
    }
    await write('endobj\n'.codeUnits);
  }

  // Objects 1 to 3 are the catalog, page tree and font. Each page then takes three.
  int pageId(int n) => 4 + (n - 1) * 3;
  await write('%PDF-1.7\n'.codeUnits);
  await object(1, '<< /Type /Catalog /Pages 2 0 R >>');
  final kids = [for (var n = 1; n <= pages; n++) '${pageId(n)} 0 R'].join(' ');
  await object(2, '<< /Type /Pages /Count $pages /Kids [$kids] >>');
  await object(3, '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>');
  for (var n = 1; n <= pages; n++) {
    final id = pageId(n);
    final (:content, :jpeg) = page(n);
    final image = jpeg == null ? '' : '/XObject << /Im ${id + 2} 0 R >>';
    await object(
      id,
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents ${id + 1} 0 R '
      '/Resources << /Font << /F1 3 0 R >> $image >> >>',
    );
    await object(id + 1, '<< /Length ${content.length} >>', content.codeUnits);
    if (jpeg == null) {
      await object(id + 2, 'null');
    } else {
      await object(
        id + 2,
        '<< /Type /XObject /Subtype /Image /Width 2480 /Height 3508 /ColorSpace /DeviceGray '
        '/BitsPerComponent 8 /Filter /DCTDecode /Length ${jpeg.length} >>',
        jpeg,
      );
    }
  }
  final xref = position;
  final count = offsets.length + 1;
  final table = StringBuffer('xref\n0 $count\n0000000000 65535 f \n');
  for (var id = 1; id < count; id++) {
    table.write('${offsets[id].toString().padLeft(10, '0')} 00000 n \n');
  }
  await write('${table}trailer\n<< /Size $count /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n'.codeUnits);
  await out.close();
  return file;
}
