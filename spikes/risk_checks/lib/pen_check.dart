import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'pen_log.dart';
import 'report.dart';

/// Outlives the page, so leaving and coming back loses nothing. Only Start over clears it.
var _log = PenLog();

/// Pen draws, finger scrolls. Two passes: smoothed ink, or the raw samples as dots.
class PenCheckPage extends StatefulWidget {
  const PenCheckPage({super.key});

  @override
  State<PenCheckPage> createState() => _PenCheckPageState();
}

class _PenCheckPageState extends State<PenCheckPage> {
  var _scroll = Offset.zero;
  var _dots = false;
  var _live = 'Write with the pen. Scroll with a finger.';

  void _pen(PointerEvent event, void Function() record) {
    setState(() {
      record();
      _live =
          '${event.kind.name}, pressure ${PenLog.pressureOf(event).toStringAsFixed(3)}, '
          'tilt ${event.tilt.toStringAsFixed(2)}';
    });
  }

  @override
  Widget build(BuildContext context) {
    Offset page(PointerEvent event) => event.localPosition - _scroll;
    return Scaffold(
      appBar: AppBar(title: const Text('1. Pen')),
      body: Column(
        children: [
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton(onPressed: () => showReport(context, _log.report()), child: const Text('Show result')),
              TextButton(onPressed: () => setState(() => _log = PenLog()), child: const Text('Start over')),
              TextButton(
                onPressed: () => setState(() => _dots = !_dots),
                child: Text(_dots ? 'Showing samples' : 'Showing ink'),
              ),
              Text(_live),
            ],
          ),
          Expanded(
            child: ClipRect(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (e) => _pen(e, () => _log.down(e, page(e))),
                onPointerMove: (e) => _pen(e, () {
                  if (e.kind == PointerDeviceKind.touch && !_log.penDown) _scroll += e.delta;
                  _log.move(e, page(e));
                }),
                onPointerUp: _log.end,
                onPointerCancel: _log.end,
                onPointerHover: (e) => _pen(e, () => _log.hover(e)),
                child: CustomPaint(painter: _Ink(_log, _scroll, _dots), size: Size.infinite),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Ink extends CustomPainter {
  _Ink(this.log, this.scroll, this.dots);
  final PenLog log;
  final Offset scroll;
  final bool dots;

  @override
  void paint(Canvas canvas, Size size) {
    final rule = Paint()..color = const Color(0x22000000);
    for (var y = scroll.dy % 40; y < size.height; y += 40) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), rule);
    }
    canvas.translate(scroll.dx, scroll.dy);
    final ink = Paint()
      ..color = const Color(0xFF1B2A41)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final stroke in log.strokes) {
      if (dots) {
        for (final sample in stroke) {
          canvas.drawCircle(sample.at, 1 + sample.pressure * 3, ink..strokeWidth = 1);
        }
        continue;
      }
      // Curves through the midpoints, the usual cheap smoothing.
      for (var i = 1; i < stroke.length; i++) {
        final before = stroke[i - 1], now = stroke[i];
        final from = i == 1 ? before.at : (stroke[i - 2].at + before.at) / 2;
        final to = (before.at + now.at) / 2;
        canvas.drawPath(
          Path()
            ..moveTo(from.dx, from.dy)
            ..quadraticBezierTo(before.at.dx, before.at.dy, to.dx, to.dy),
          ink..strokeWidth = 0.8 + now.pressure * 5,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Ink old) => true;
}
