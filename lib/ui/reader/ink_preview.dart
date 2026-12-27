import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Vertices;

import 'package:material_ui/material_ui.dart';

import '../../data/ink.dart';
import '../../design/tokens.dart';
import 'ink_mesh.dart';
import 'reader_engine.dart';

/// Handwriting in the list of notes, no larger than on the page.
class InkPreview extends StatefulWidget {
  const InkPreview({super.key, required this.ink, required this.page});

  final Uint8List ink;

  final InkPage page;

  @override
  State<InkPreview> createState() => _InkPreviewState();
}

class _InkPreviewState extends State<InkPreview> {
  late Vertices? _mesh;
  late Rect _box;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(InkPreview old) {
    super.didUpdateWidget(old);
    if (identical(old.ink, widget.ink) && old.page == widget.page) return;
    _mesh?.dispose();
    _read();
  }

  @override
  void dispose() {
    _mesh?.dispose();
    super.dispose();
  }

  void _read() {
    final strokes = decodeInk(widget.ink) ?? const [];
    final aspect = widget.page.aspect;
    final box = inkBounds(strokes);
    _mesh = inkMesh(strokes, aspect);
    // The points are the middle of the line, which is thicker.
    _box = Rect.fromLTRB(
      box.left,
      box.top * aspect,
      box.right,
      box.bottom * aspect,
    ).inflate(InkStroke.normalWidth);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final quarters = widget.page.quarters;
      final size = quarters.isOdd ? _box.size.flipped : _box.size;
      final scale = [
        ReaderMetrics.pageWidth,
        constraints.maxWidth / size.width,
        ReaderMetrics.inkHeight / size.height,
      ].reduce(math.min);
      return Semantics(
        label: 'Handwriting',
        child: CustomPaint(
          size: size * scale,
          painter: _Ink(
            _mesh,
            _box.center,
            scale,
            quarters,
            AppColors.of(context).penInk,
          ),
        ),
      );
    },
  );
}

class _Ink extends CustomPainter {
  const _Ink(this.mesh, this.center, this.scale, this.quarters, this.color);

  final Vertices? mesh;
  final Offset center;
  final double scale;
  final int quarters;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (mesh case final mesh?) {
      canvas
        ..translate(size.width / 2, size.height / 2)
        ..rotate(quarters * math.pi / 2)
        ..scale(scale)
        ..translate(-center.dx, -center.dy)
        ..drawVertices(mesh, BlendMode.dst, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_Ink old) =>
      old.mesh != mesh || old.scale != scale || old.color != color;
}
