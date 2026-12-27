import 'dart:math' as math;
import 'dart:ui';

import 'ink.dart';

/// Half the thickness of [stroke] at [pressure]. A light touch still shows, and
/// a pressure near 0.3 gives the stroke's own width.
double _radius(InkStroke stroke, double pressure) =>
    stroke.width * (0.35 + 2.1 * pressure) / 2;

/// The longest straight piece of a curve, about 2 px on a page of normal width.
const _step = 0.0025;

/// The smooth line through the points of [stroke], with half its thickness at
/// each place. The screen and exported files both draw it.
///
/// Everything is in page widths, and [aspect] is the height of the page in
/// widths, both before the page is rotated.
List<(Offset, double)> inkLine(InkStroke stroke, double aspect) {
  final line = <(Offset, double)>[];
  void add(Offset at, double radius) {
    // Points on top of each other have no direction.
    if (line.isEmpty || (line.last.$1 - at).distance > _step / 20) {
      line.add((at, radius));
    }
  }

  final points = stroke.points;
  Offset at(int i) => Offset(points[i].x, points[i].y * aspect);
  double radius(int i) => _radius(stroke, points[i].pressure);
  if (points.isEmpty) return line;
  add(at(0), radius(0));
  // Curves from middle to middle, with each sample pulling at one.
  for (var i = 1; i < points.length - 1; i++) {
    final from = i == 1 ? at(0) : (at(i - 1) + at(i)) / 2;
    final to = (at(i) + at(i + 1)) / 2;
    final thick = i == 1 ? radius(0) : (radius(i - 1) + radius(i)) / 2;
    final thin = (radius(i) + radius(i + 1)) / 2;
    final pieces = math.max(1, ((to - from).distance / _step).ceil());
    for (var piece = 1; piece <= pieces; piece++) {
      final t = piece / pieces;
      add(
        from * ((1 - t) * (1 - t)) + at(i) * (2 * t * (1 - t)) + to * (t * t),
        lerpDouble(thick, thin, t)!,
      );
    }
  }
  if (points.length > 1) add(at(points.length - 1), radius(points.length - 1));
  return line;
}
