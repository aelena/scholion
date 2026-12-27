import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

/// 40 highlights and 30 ink strokes for any page, drawn the slow or the fast way.
///
/// Everything is in page widths, so one shape serves every zoom level.
class TestOverlays {
  final _highlights = <Rect>[
    for (var i = 0; i < 40; i++) Rect.fromLTRB(0.1, 0.11 + i * 0.03, 0.5 + (i % 5) * 0.08, 0.127 + i * 0.03),
  ];
  final _meshes = <int, Vertices>{};

  static List<({Offset at, double width})> _stroke(Random rng) {
    final start = Offset(0.1 + rng.nextDouble() * 0.7, 0.1 + rng.nextDouble() * 1.2);
    var y = start.dy;
    return [
      for (var i = 0; i < 61; i++)
        (at: Offset(start.dx + i * 0.002, y += sin(i / 4) * 0.004), width: 0.001 + i / 30000),
    ];
  }

  static Iterable<List<({Offset at, double width})>> _strokes(int page) {
    final rng = Random(page);
    return Iterable.generate(30, (_) => _stroke(rng));
  }

  void paint(Canvas canvas, Rect page, int number, {required bool cheapBlend, required bool inkAsMesh}) {
    canvas
      ..save()
      ..translate(page.left, page.top)
      ..scale(page.width);
    // On white paper both give the same colour. Multiply makes Impeller copy the
    // screen for every rectangle, modulate is done by the graphics card in passing.
    final highlight = cheapBlend
        ? (Paint()
            ..color = const Color(0xFFF2E1C0)
            ..blendMode = BlendMode.modulate)
        : (Paint()
            ..color = const Color(0x55D9A441)
            ..blendMode = BlendMode.multiply);
    for (final rect in _highlights) {
      canvas.drawRect(rect, highlight);
    }
    final ink = Paint()..color = const Color(0xFF274C77);
    if (inkAsMesh) {
      if (_meshes.length > 60) _meshes.remove(_meshes.keys.first)!.dispose();
      canvas.drawVertices(_meshes[number] ??= _mesh(number), BlendMode.dst, ink);
    } else {
      ink
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      for (final stroke in _strokes(number)) {
        for (var i = 1; i < stroke.length; i++) {
          canvas.drawLine(stroke[i - 1].at, stroke[i].at, ink..strokeWidth = stroke[i].width);
        }
      }
    }
    canvas.restore();
  }

  /// All strokes of a page as one set of triangles, drawn in a single call.
  static Vertices _mesh(int page) {
    final points = <double>[];
    void add(Offset a, Offset b, Offset c) => points.addAll([a.dx, a.dy, b.dx, b.dy, c.dx, c.dy]);
    for (final stroke in _strokes(page)) {
      Offset? left, right;
      for (var i = 0; i < stroke.length; i++) {
        final along = stroke[min(i + 1, stroke.length - 1)].at - stroke[max(i - 1, 0)].at;
        final side = Offset(-along.dy, along.dx) / along.distance * (stroke[i].width / 2);
        final nextLeft = stroke[i].at + side, nextRight = stroke[i].at - side;
        if (left != null) {
          add(left, right!, nextLeft);
          add(right, nextRight, nextLeft);
        }
        (left, right) = (nextLeft, nextRight);
      }
    }
    return Vertices.raw(VertexMode.triangles, Float32List.fromList(points));
  }
}
