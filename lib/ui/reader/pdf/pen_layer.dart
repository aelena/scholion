import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/ink.dart';

/// Lies over the pages while the pen is out. The pen and the mouse draw, a
/// finger scrolls, and a palm beside the pen does nothing.
class PenLayer extends StatefulWidget {
  const PenLayer({
    super.key,
    required this.onDown,
    required this.onMove,
    required this.onUp,
    required this.onCancel,
    required this.live,
    required this.paint,
  });

  final void Function(PointerEvent event) onDown;
  final void Function(PointerEvent event) onMove;
  final void Function(PointerEvent event) onUp;
  final VoidCallback onCancel;

  /// Changes with every sample, when only this layer is drawn again.
  final Listenable live;
  final void Function(Canvas canvas) paint;

  @override
  State<PenLayer> createState() => _PenLayerState();
}

class _PenLayerState extends State<PenLayer> {
  int? _pointer;

  /// When the pen was last on the screen or just above it.
  Duration _lastPen = -_palmTime;

  /// A touch this soon after the pen is the hand that holds it.
  static const _palmTime = Duration(milliseconds: 500);

  static bool _isPen(PointerEvent event) => switch (event.kind) {
    PointerDeviceKind.stylus || PointerDeviceKind.invertedStylus => true,
    _ => false,
  };

  bool _claims(PointerDownEvent event) =>
      _isPen(event) ||
      event.kind == PointerDeviceKind.mouse &&
          event.buttons == kPrimaryButton ||
      event.kind == PointerDeviceKind.touch &&
          (_pointer != null || event.timeStamp - _lastPen < _palmTime);

  void _onDown(PointerDownEvent event) {
    if (_pointer != null || event.kind == PointerDeviceKind.touch) return;
    if (!_claims(event)) return;
    _see(event);
    _pointer = event.pointer;
    widget.onDown(event);
  }

  void _onMove(PointerMoveEvent event) {
    _see(event);
    if (event.pointer == _pointer) widget.onMove(event);
  }

  void _onUp(PointerUpEvent event) {
    _see(event);
    if (event.pointer != _pointer) return;
    _pointer = null;
    widget.onUp(event);
  }

  void _onCancel(PointerCancelEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    widget.onCancel();
  }

  void _see(PointerEvent event) {
    if (_isPen(event)) _lastPen = event.timeStamp;
  }

  @override
  void dispose() {
    // The pen was put away in the middle of a stroke.
    if (_pointer != null) widget.onCancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.precise,
    opaque: false,
    hitTestBehavior: HitTestBehavior.translucent,
    child: Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: _onUp,
      onPointerCancel: _onCancel,
      onPointerHover: _see,
      child: RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        gestures: {
          _Claim: GestureRecognizerFactoryWithHandlers<_Claim>(
            () => _Claim(_claims),
            (_) {},
          ),
        },
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _Live(widget.live, widget.paint),
          ),
        ),
      ),
    ),
  );
}

/// Takes a pointer away from everything below, at once.
class _Claim extends EagerGestureRecognizer {
  _Claim(this.claims);

  final bool Function(PointerDownEvent event) claims;

  @override
  bool isPointerAllowed(PointerDownEvent event) => claims(event);
}

class _Live extends CustomPainter {
  _Live(Listenable live, this.draw) : super(repaint: live);

  final void Function(Canvas canvas) draw;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas);

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_Live old) => true;
}

/// Zero to one, whatever range the platform reports. A mouse has no pressure
/// and draws with the normal width.
double pressureOf(PointerEvent event) {
  final range = event.pressureMax - event.pressureMin;
  if (event.kind == PointerDeviceKind.mouse || range <= 0) return _noPressure;
  return ((event.pressure - event.pressureMin) / range).clamp(0, 1);
}

const _noPressure = 0.31;

/// The points of one stroke while it is drawn.
class StrokeInProgress {
  StrokeInProgress(this.pageIndex, this.startedAt, this.pen);

  final int pageIndex;
  final Duration startedAt;
  final Pen pen;
  final points = <InkPoint>[];

  InkStroke get stroke =>
      InkStroke(points: points, color: pen.color.name, width: pen.width);
}
