import 'dart:convert';
import 'dart:typed_data';

/// One page of short lines that is turned, cropped or set in two columns. The
/// reader sees the same upright text on every one of them.
class PlacedPdf {
  const PlacedPdf({this.quarters = 0, this.isCropped = false});

  /// Turned clockwise by the page's own `/Rotate`.
  final int quarters;

  /// The page is larger than what is shown of it, unevenly on every side.
  final bool isCropped;

  /// The page as it is seen.
  static const width = 400.0;
  static const height = 500.0;

  static const size = 14.0;
  static const leftColumn = 40.0;
  static const rightColumn = 220.0;
  static const _words = [
    ['Some books are', 'to be tasted', 'others to be', 'swallowed'],
    ['Reading maketh', 'a full man', 'conference a', 'ready man'],
  ];

  /// The baseline of the line at [index], from the top.
  static double line(int index) => 80 + index * 24;

  double get _left => isCropped ? 70 : 0;
  double get _bottom => isCropped ? 30 : 0;

  /// The size before the page is turned.
  double get _across => quarters.isOdd ? height : width;
  double get _down => quarters.isOdd ? width : height;

  /// The point of the file that is seen [x] from the left and [y] from the top.
  (double, double) _pointAt(double x, double y) {
    final (across, up) = switch (quarters) {
      1 => (y, x),
      2 => (width - x, y),
      3 => (height - y, width - x),
      _ => (x, height - y),
    };
    return (_left + across, _bottom + up);
  }

  /// The same point as the spec stores it: a fraction of the crop box before
  /// the page is turned, from its top left.
  (double, double) stored(double x, double y) {
    final (across, up) = _pointAt(x, y);
    return ((across - _left) / _across, 1 - (up - _bottom) / _down);
  }

  Uint8List build() {
    // Turns the letters back, so that they are seen upright.
    final turn = const ['1 0 0 1', '0 1 -1 0', '-1 0 0 -1', '0 -1 1 0'];
    final text = StringBuffer();
    for (final (column, lines) in _words.indexed) {
      for (final (index, words) in lines.indexed) {
        final (x, y) = _pointAt(
          column == 0 ? leftColumn : rightColumn,
          line(index),
        );
        text.write(
          'BT /F1 $size Tf ${turn[quarters]} $x $y Tm ($words) Tj ET\n',
        );
      }
    }
    final box = '[$_left $_bottom ${_left + _across} ${_bottom + _down}]';
    final media = isCropped
        ? '[0 0 ${_left + _across + 50} ${_bottom + _down + 90}]'
        : box;
    final objects = [
      '<< /Type /Catalog /Pages 2 0 R >>',
      '<< /Type /Pages /Count 1 /Kids [3 0 R] >>',
      '<< /Type /Page /Parent 2 0 R /MediaBox $media /CropBox $box '
          '/Rotate ${quarters * 90} /Contents 4 0 R '
          '/Resources << /Font << /F1 5 0 R >> >> >>',
      '<< /Length ${text.length} >>\nstream\n${text}endstream',
      '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    ];
    final out = StringBuffer('%PDF-1.7\n');
    final offsets = <int>[];
    for (final (index, object) in objects.indexed) {
      offsets.add(out.length);
      out.write('${index + 1} 0 obj\n$object\nendobj\n');
    }
    final table = out.length;
    out.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
    for (final offset in offsets) {
      out.write('${'$offset'.padLeft(10, '0')} 00000 n \n');
    }
    out.write(
      'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n'
      'startxref\n$table\n%%EOF\n',
    );
    return latin1.encode('$out');
  }
}
