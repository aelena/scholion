import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../../data/ink.dart';

/// Turns strokes into triangles once, so that a page full of writing is drawn
/// with a few calls at any zoom: see docs/decisions/m0-pdf.md.
///
/// Everything is in page widths, and [aspect] is the height of the page in
/// widths, both before the page is rotated. Null when there is nothing.
Vertices? inkMesh(Iterable<InkStroke> strokes, double aspect) {
  final out = <double>[];
  for (final stroke in strokes) {
    _addStroke(out, stroke, aspect);
  }
  if (out.isEmpty) return null;
  return Vertices.raw(VertexMode.triangles, Float32List.fromList(out));
}

/// Half the thickness of [stroke] at [pressure]. A light touch still shows, and
/// a pressure near 0.3 gives the stroke's own width.
double _radius(InkStroke stroke, double pressure) =>
    stroke.width * (0.35 + 2.1 * pressure) / 2;

/// The longest straight piece of a curve, about 2 px on a page of normal width.
const _step = 0.0025;

void _addStroke(List<double> out, InkStroke stroke, double aspect) {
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
  if (points.isEmpty) return;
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

  _addDisc(out, line.first);
  if (line.length == 1) return;
  _addDisc(out, line.last);
  Offset? direction;
  for (var i = 1; i < line.length; i++) {
    final (a, ra) = line[i - 1];
    final (b, rb) = line[i];
    final along = (b - a) / (b - a).distance;
    // Without this a gap would open on the outside of a bend.
    if (direction != null &&
        direction.dx * along.dx + direction.dy * along.dy < 0.97) {
      _addDisc(out, line[i - 1]);
    }
    direction = along;
    final side = Offset(-along.dy, along.dx);
    _addTriangle(out, a + side * ra, a - side * ra, b + side * rb);
    _addTriangle(out, a - side * ra, b - side * rb, b + side * rb);
  }
}

void _addTriangle(List<double> out, Offset a, Offset b, Offset c) => out
  ..add(a.dx)
  ..add(a.dy)
  ..add(b.dx)
  ..add(b.dy)
  ..add(c.dx)
  ..add(c.dy);

const _corners = 10;

void _addDisc(List<double> out, (Offset, double) at) {
  Offset corner(int i) =>
      at.$1 + Offset.fromDirection(2 * math.pi * i / _corners, at.$2);
  for (var i = 0; i < _corners; i++) {
    _addTriangle(out, at.$1, corner(i), corner(i + 1));
  }
}

/// Whether the line from [from] to [to] touches [stroke], all in page widths.
bool touchesInk(InkStroke stroke, Offset from, Offset to, double aspect) {
  final reach = _reach + stroke.width;
  Offset? last;
  for (final point in stroke.points) {
    final at = Offset(point.x, point.y * aspect);
    if (_distance(at, from, to) < reach ||
        last != null && _crosses(last, at, from, to)) {
      return true;
    }
    last = at;
  }
  return false;
}

/// How close the eraser has to come.
const _reach = 0.006;

double _distance(Offset at, Offset from, Offset to) {
  final way = to - from;
  if (way.distanceSquared == 0) return (at - from).distance;
  final t =
      ((at - from).dx * way.dx + (at - from).dy * way.dy) / way.distanceSquared;
  return (at - from - way * t.clamp(0, 1).toDouble()).distance;
}

bool _crosses(Offset a, Offset b, Offset c, Offset d) {
  double side(Offset p, Offset q, Offset r) =>
      (q.dx - p.dx) * (r.dy - p.dy) - (q.dy - p.dy) * (r.dx - p.dx);
  return side(a, b, c) * side(a, b, d) < 0 && side(c, d, a) * side(c, d, b) < 0;
}
