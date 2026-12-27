import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

/// One sample of a pen. Its place is a fraction of the page's crop box before
/// the page is rotated, from its top left.
typedef InkPoint = ({double x, double y, double pressure, int millis});

/// The names of docs/DESIGN.md, with [ink] for writing. Each theme draws them
/// in its own way.
enum PenColor { ink, slate, sage, ochre, rose }

/// What the pen writes with.
class Pen {
  const Pen({this.color = PenColor.ink, this.width = InkStroke.normalWidth});

  /// The usual pen for anything that cannot be read.
  factory Pen.parse(String? json) {
    try {
      if (jsonDecode(json ?? '') case {
        'color': final String color,
        'width': final num width,
      }) {
        return Pen(
          color: PenColor.values.asNameMap()[color] ?? PenColor.ink,
          width: width.toDouble().clamp(thinnest, thickest),
        );
      }
    } on FormatException {
      // Nothing was kept yet.
    }
    return const Pen();
  }

  /// In fractions of the page width: about 0.2 and 2.5 mm on a sheet of A4.
  static const thinnest = 0.001;
  static const thickest = 0.012;

  final PenColor color;
  final double width;

  Pen copyWith({PenColor? color, double? width}) =>
      Pen(color: color ?? this.color, width: width ?? this.width);

  String toJson() => jsonEncode({'color': color.name, 'width': width});
}

/// One line drawn without lifting the pen.
class InkStroke {
  const InkStroke({
    required this.points,
    this.tool = 'pen',
    this.color = 'ink',
    this.width = normalWidth,
  });

  /// In fractions of the page width, for a light hand.
  static const normalWidth = 0.003;

  final List<InkPoint> points;
  final String tool;
  final String color;
  final double width;

  /// Ink of a colour that this version does not know is drawn in the usual one,
  /// and keeps its name.
  PenColor get penColor => PenColor.values.asNameMap()[color] ?? PenColor.ink;

  InkStroke withColor(PenColor color) =>
      InkStroke(points: points, tool: tool, color: color.name, width: width);

  static InkStroke? _tryParse(Object? json) {
    if (json
        case {'points': final List<Object?> points, 'width': final num width} &&
            final Map<String, Object?> all) {
      return InkStroke(
        tool: '${all['tool'] ?? 'pen'}',
        color: '${all['color'] ?? 'ink'}',
        width: width.toDouble(),
        points: [
          for (final point in points)
            if (point case [
              final num x,
              final num y,
              final num pressure,
              final num millis,
              ...,
            ])
              (
                x: x.toDouble(),
                y: y.toDouble(),
                pressure: pressure.toDouble(),
                millis: millis.toInt(),
              ),
        ],
      );
    }
    return null;
  }

  Map<String, Object?> _toJson() => {
    'tool': tool,
    'color': color,
    'width': width,
    'points': [
      for (final (:x, :y, :pressure, :millis) in points)
        [_short(x, 1e5), _short(y, 1e5), _short(pressure, 1e3), millis],
    ],
  };

  static double _short(double value, double steps) =>
      (value * steps).roundToDouble() / steps;
}

const _version = 3;
final _gzip = GZipCodec(level: 1);

/// The ink file of docs/SPEC.md, 3.3.
Uint8List encodeInk(List<InkStroke> strokes) => Uint8List.fromList(
  _gzip.encode(
    utf8.encode(
      jsonEncode({
        'schema_version': _version,
        'strokes': [for (final stroke in strokes) stroke._toJson()],
      }),
    ),
  ),
);

/// Null for ink this version cannot read, which is kept and not drawn.
List<InkStroke>? decodeInk(Uint8List payload) {
  try {
    if (jsonDecode(utf8.decode(_gzip.decode(payload)))
        case {
          'schema_version': final int version,
          'strokes': final List<Object?> strokes,
        }
        when version <= _version) {
      return [for (final stroke in strokes) ?InkStroke._tryParse(stroke)];
    }
  } on FormatException {
    // Damaged.
  }
  return null;
}

/// What the points of [strokes] cover.
Rect inkBounds(List<InkStroke> strokes) {
  final all = [for (final stroke in strokes) ...stroke.points];
  if (all.isEmpty) return Rect.zero;
  var box = Rect.fromLTWH(all.first.x, all.first.y, 0, 0);
  for (final (:x, :y, pressure: _, millis: _) in all) {
    box = box.expandToInclude(Rect.fromLTWH(x, y, 0, 0));
  }
  return box;
}
