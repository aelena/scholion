import 'dart:math' as math;
import 'dart:ui';

import 'package:pdfrx/pdfrx.dart';

import '../../../data/annotation.dart';

/// Places on a page as they are stored: fractions of the crop box before the
/// page is rotated, from its top left. See docs/SPEC.md, 3.3.
extension PdfPlaces on PdfPage {
  bool get _isTurned => rotation.index.isOdd;

  /// The stored form of a rectangle in PDF points. pdfrx already counts those
  /// from the crop box, and before rotation.
  Rect placeOf(PdfRect rect) {
    final across = _isTurned ? height : width;
    final down = _isTurned ? width : height;
    return Rect.fromLTRB(
      (rect.left / across).clamp(0, 1),
      (1 - rect.top / down).clamp(0, 1),
      (rect.right / across).clamp(0, 1),
      (1 - rect.bottom / down).clamp(0, 1),
    );
  }

  /// The stored form of a point that is seen at [position] on the page, which
  /// is drawn at [on]. Never outside the page.
  Offset stored(Offset position, Rect on) {
    final seen = Offset(
      ((position.dx - on.left) / on.width).clamp(0, 1),
      ((position.dy - on.top) / on.height).clamp(0, 1),
    );
    return _turn(seen & Size.zero, 4 - rotation.index).topLeft;
  }

  /// The height in widths, before the page is turned.
  double get aspect => _isTurned ? width / height : height / width;

  /// Makes one unit of [canvas] the width of the page before it is turned, with
  /// the origin at its top left, for a page that is drawn at [on].
  void turnCanvas(Canvas canvas, Rect on) {
    final across = _isTurned ? on.height : on.width;
    canvas.translate(on.left, on.top);
    switch (rotation.index) {
      case 1:
        canvas.translate(on.width, 0);
      case 2:
        canvas.translate(on.width, on.height);
      case 3:
        canvas.translate(0, on.height);
    }
    canvas
      ..rotate(rotation.index * math.pi / 2)
      ..scale(across);
  }

  /// Where the stored [place] is seen on the page, which is drawn at [on].
  Rect show(Rect place, Rect on) {
    final seen = _turn(place, rotation.index);
    return Rect.fromLTRB(
      on.left + seen.left * on.width,
      on.top + seen.top * on.height,
      on.left + seen.right * on.width,
      on.top + seen.bottom * on.height,
    );
  }
}

/// Turns [rect] on a page of size 1 by [quarters] clockwise.
Rect _turn(Rect rect, int quarters) => switch (quarters % 4) {
  1 => Rect.fromLTRB(1 - rect.bottom, rect.left, 1 - rect.top, rect.right),
  2 => Rect.fromLTRB(
    1 - rect.right,
    1 - rect.bottom,
    1 - rect.left,
    1 - rect.top,
  ),
  3 => Rect.fromLTRB(rect.top, 1 - rect.right, rect.bottom, 1 - rect.left),
  _ => rect,
};

/// The words of [range] and their place, or null when there are only blanks.
Passage? passageOf(PdfPageTextRange range, PdfPage page) {
  final all = range.pageText.fullText;
  var (start, end) = (range.start, math.min(range.end, all.length));
  while (start < end && _isBlank(all, start)) {
    start++;
  }
  while (start < end && _isBlank(all, end - 1)) {
    end--;
  }
  if (start >= end) return null;
  final words = PdfPageTextRange(
    pageText: range.pageText,
    start: start,
    end: end,
  );
  return (
    text: readable(words.text),
    anchor: PdfAnchor(
      pageIndex: page.pageNumber - 1,
      charStart: start,
      charEnd: end,
      rects: _linesOf(words, page),
      prefix: readable(all.substring(math.max(0, start - _quoted), start)),
      suffix: readable(all.substring(end, math.min(all.length, end + _quoted))),
    ),
  );
}

/// Letters kept from before and after a passage.
const _quoted = 32;

bool _isBlank(String text, int index) => text[index].trim().isEmpty;

/// Text without the line breaks of the page, and with words that were split
/// between two lines put together again.
String readable(String text) => text
    .replaceAllMapped(_split, (match) => '${match[1]}${match[2]}')
    .replaceAllMapped(_hyphen, (match) => match[1]!)
    .replaceAll(_blanks, ' ');

/// A hyphen, or the mark PDFium puts in its place, at the end of a line.
final _split = RegExp(
  r'(\p{Ll})(?:[-\u2010\u00ad][ \t]*[\r\n]+|[\u0002\ufffe][ \t\r\n]*)(\p{Ll})',
  unicode: true,
);

/// Any other hyphen there belongs to the word, or to a range of numbers.
final _hyphen = RegExp(r'(\S[-\u2010])[ \t]*[\r\n]+');
final _blanks = RegExp(r'[\s\x00-\x1f]+');

/// One rectangle for each line, instead of one for each word or font.
List<Rect> _linesOf(PdfPageTextRange words, PdfPage page) {
  final turns = page.rotation.index;
  final lines = <Rect>[];
  for (final part in words.enumerateFragmentBoundingRects()) {
    // As the reader sees it, where a line runs across.
    final own = _turn(page.placeOf(part.bounds), turns);
    if (own.isEmpty) continue;
    // As high as the line, not as the letters that happen to be selected.
    final line = _turn(page.placeOf(part.fragment.bounds), turns);
    final rect = line.width >= line.height || line.height < own.height * 2
        ? Rect.fromLTRB(own.left, line.top, own.right, line.bottom)
        : own;
    final last = lines.lastOrNull;
    if (last != null && _isSameLine(last, rect, page.width / page.height)) {
      lines.last = last.expandToInclude(rect);
    } else {
      lines.add(rect);
    }
  }
  return [for (final line in lines) _turn(line, 4 - turns)];
}

/// [aspect] is the page's width in heights, because fractions of the two are
/// not the same length.
bool _isSameLine(Rect a, Rect b, double aspect) {
  final shared = math.min(a.bottom, b.bottom) - math.max(a.top, b.top);
  if (shared < math.min(a.height, b.height) / 2) return false;
  final gap = math.max(a.left, b.left) - math.min(a.right, b.right);
  return gap * aspect < math.max(a.height, b.height) * 1.5;
}
