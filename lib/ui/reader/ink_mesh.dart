import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../../data/ink.dart';
import '../../data/ink_line.dart';
import '../../design/tokens.dart';

/// Strokes turned into triangles once, so that a page full of writing is drawn
/// with a few calls at any zoom: see docs/decisions/m0-pdf.md.
///
/// Everything is in page widths, and the aspect is the height of the page in
/// widths, both before the page is rotated.
class InkMesh {
  InkMesh(Iterable<InkStroke> strokes, double aspect) {
    PenColor? color;
    var out = <double>[];
    void end() {
      if (out.isEmpty) return;
      _parts.add((
        color!,
        Vertices.raw(VertexMode.triangles, Float32List.fromList(out)),
      ));
      out = [];
    }

    // In the order they were drawn, so that later ink lies above.
    for (final stroke in strokes) {
      if (stroke.penColor != color) end();
      color = stroke.penColor;
      _addStroke(out, stroke, aspect);
    }
    end();
  }

  final _parts = <(PenColor, Vertices)>[];

  void paint(Canvas canvas, PenColors colors) {
    for (final (color, mesh) in _parts) {
      canvas.drawVertices(
        mesh,
        BlendMode.dst,
        Paint()..color = colors.of(color),
      );
    }
  }

  void dispose() {
    for (final (_, mesh) in _parts) {
      mesh.dispose();
    }
  }
}

void _addStroke(List<double> out, InkStroke stroke, double aspect) {
  final line = inkLine(stroke, aspect);
  if (line.isEmpty) return;
  _addDisc(out, line.first);
  if (line.length == 1) return;
  _addDisc(out, line.last);
  Offset along(int i) {
    final way = line[i].$1 - line[i - 1].$1;
    return way / way.distance;
  }

  Offset across(Offset direction) => Offset(-direction.dy, direction.dx);
  var direction = along(1);
  var start = across(direction);
  for (var i = 1; i < line.length; i++) {
    final (a, ra) = line[i - 1];
    final (b, rb) = line[i];
    final next = i + 1 < line.length ? along(i + 1) : direction;
    final isBend =
        direction.dx * next.dx + direction.dy * next.dy < _straightEnough;
    // Neighbours share their corners, or a gap would open on the outside of
    // every turn of a thick line. A sharp one is rounded instead.
    var end = across(direction);
    if (isBend) {
      _addDisc(out, line[i]);
    } else {
      final middle = direction + next;
      end = across(middle / middle.distance);
    }
    _addTriangle(out, a + start * ra, a - start * ra, b + end * rb);
    _addTriangle(out, a - start * ra, b - end * rb, b + end * rb);
    direction = next;
    start = isBend ? across(next) : end;
  }
}

/// The cosine of the turn from which a corner is rounded.
const _straightEnough = 0.97;

void _addTriangle(List<double> out, Offset a, Offset b, Offset c) => out
  ..add(a.dx)
  ..add(a.dy)
  ..add(b.dx)
  ..add(b.dy)
  ..add(c.dx)
  ..add(c.dy);

void _addDisc(List<double> out, (Offset, double) at) {
  // A thick end would show the corners of a small number.
  final corners = at.$2 < InkStroke.normalWidth ? 10 : 24;
  Offset corner(int i) =>
      at.$1 + Offset.fromDirection(2 * math.pi * i / corners, at.$2);
  for (var i = 0; i < corners; i++) {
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
