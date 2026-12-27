import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'ink.dart';

enum AnnotationKind { highlight, note, ink }

/// The names of docs/DESIGN.md. Each theme draws them in its own way.
enum HighlightColor { ochre, sage, slate, rose }

/// Where an annotation belongs in a PDF.
class PdfAnchor {
  const PdfAnchor({
    required this.pageIndex,
    required this.rects,
    this.charStart,
    this.charEnd,
    this.prefix = '',
    this.suffix = '',
  });

  /// Null for an anchor this version cannot read, such as one in an EPUB.
  static PdfAnchor? tryParse(String json) {
    try {
      if (jsonDecode(json)
          case {
                'type': 'pdf',
                'page_index': final int pageIndex,
                'rects': final List<Object?> rects,
              } &&
              final Map<String, Object?> all
          when pageIndex >= 0) {
        final quote = switch (all['quote']) {
          final Map<String, Object?> quote => quote,
          _ => const <String, Object?>{},
        };
        String words(String key) => switch (quote[key]) {
          final String words => words,
          _ => '',
        };
        return PdfAnchor(
          pageIndex: pageIndex,
          rects: [
            for (final rect in rects)
              if (rect case {
                'x': final num x,
                'y': final num y,
                'w': final num w,
                'h': final num h,
              })
                Rect.fromLTWH(
                  x.toDouble(),
                  y.toDouble(),
                  w.toDouble(),
                  h.toDouble(),
                ),
          ],
          charStart: switch (all['char_start']) {
            final int at => at,
            _ => null,
          },
          charEnd: switch (all['char_end']) {
            final int at => at,
            _ => null,
          },
          prefix: words('prefix'),
          suffix: words('suffix'),
        );
      }
    } on FormatException {
      // Treated like any other unreadable anchor.
    }
    return null;
  }

  /// Starts at 0.
  final int pageIndex;

  /// One for each line, in fractions of the page's crop box before the page is
  /// rotated, from its top left.
  final List<Rect> rects;

  /// Where the words are in the page's text, as the PDF engine numbers it.
  final int? charStart;
  final int? charEnd;

  /// The words just before and after, to find the place by if all else fails.
  final String prefix;
  final String suffix;

  String toJson() => jsonEncode({
    'type': 'pdf',
    'page_index': pageIndex,
    'char_start': ?charStart,
    'char_end': ?charEnd,
    'rects': [
      for (final rect in rects)
        {
          'x': _short(rect.left),
          'y': _short(rect.top),
          'w': _short(rect.width),
          'h': _short(rect.height),
        },
    ],
    'quote': {'prefix': prefix, 'suffix': suffix},
  });

  /// A thousandth of a pixel on any page is close enough.
  static double _short(double value) => (value * 1e6).roundToDouble() / 1e6;
}

/// Words selected on one page.
typedef Passage = ({String text, PdfAnchor anchor});

/// A highlight, a note or ink in a book. Field names follow docs/schema.
class Annotation {
  const Annotation({
    required this.id,
    required this.bookId,
    required this.kind,
    required this.anchorJson,
    required this.createdAt,
    this.anchor,
    this.text,
    this.note,
    this.colorName,
    this.inkRef,
    this.ink,
    this.enrichmentJson,
    this.needsReview = false,
    this.extraJson,
  });

  /// A new highlight of [passage].
  factory Annotation.highlight({
    required String bookId,
    required Passage passage,
    required HighlightColor color,
    required DateTime now,
  }) => Annotation(
    id: 'ann_${newUlid(now)}',
    bookId: bookId,
    kind: AnnotationKind.highlight,
    anchorJson: passage.anchor.toJson(),
    anchor: passage.anchor,
    text: passage.text,
    colorName: color.name,
    createdAt: '${now.toUtc().toIso8601String().substring(0, 19)}Z',
  );

  /// New ink on one page.
  factory Annotation.ink({
    required String bookId,
    required int pageIndex,
    required List<InkStroke> strokes,
    required DateTime now,
  }) {
    final id = 'ann_${newUlid(now)}';
    return Annotation(
      id: id,
      bookId: bookId,
      kind: AnnotationKind.ink,
      anchorJson: '',
      colorName: 'ink',
      inkRef: 'ink/$bookId/$id.json.gz',
      createdAt: '${now.toUtc().toIso8601String().substring(0, 19)}Z',
    ).withStrokes(pageIndex, strokes);
  }

  final String id;
  final String bookId;
  final AnnotationKind kind;

  /// The words it marks.
  final String? text;

  /// What the user wrote, as Markdown. Never empty: then it is null.
  final String? note;

  /// Kept as a name, so that a colour from a newer version is not lost.
  final String? colorName;

  /// Kept as it came, for the same reason.
  final String anchorJson;

  /// Null when this version cannot place it.
  final PdfAnchor? anchor;
  final String? inkRef;

  /// The strokes, as they are stored: see [decodeInk].
  final Uint8List? ink;
  final String createdAt;

  // Carried along, so that undoing a deletion brings everything back.
  final String? enrichmentJson;
  final bool needsReview;
  final String? extraJson;

  HighlightColor? get color => HighlightColor.values.asNameMap()[colorName];

  Annotation withColor(HighlightColor color) => _with(colorName: color.name);

  Annotation withNote(String? note) {
    final written = note == null || note.trim().isEmpty ? null : note;
    return _with(note: () => written);
  }

  /// The same ink with other [strokes], and the anchor that covers them.
  Annotation withStrokes(int pageIndex, List<InkStroke> strokes) => _with(
    ink: encodeInk(strokes),
    anchor: PdfAnchor(pageIndex: pageIndex, rects: [inkBounds(strokes)]),
  );

  Annotation _with({
    String? colorName,
    String? Function()? note,
    Uint8List? ink,
    PdfAnchor? anchor,
  }) => Annotation(
    id: id,
    bookId: bookId,
    kind: kind,
    anchorJson: anchor?.toJson() ?? anchorJson,
    anchor: anchor ?? this.anchor,
    text: text,
    note: note == null ? this.note : note(),
    colorName: colorName ?? this.colorName,
    inkRef: inkRef,
    ink: ink ?? this.ink,
    createdAt: createdAt,
    enrichmentJson: enrichmentJson,
    needsReview: needsReview,
    extraJson: extraJson,
  );
}

final _random = Random.secure();

/// 26 letters that sort by time: 10 for the milliseconds, 16 at random.
String newUlid(DateTime now) {
  const letters = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  final millis = now.millisecondsSinceEpoch;
  return [
    for (var i = 9; i >= 0; i--) letters[(millis ~/ pow(32, i)) % 32],
    for (var i = 0; i < 16; i++) letters[_random.nextInt(32)],
  ].join();
}
