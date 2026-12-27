import 'dart:math';

import 'package:flutter/gestures.dart';

import 'report.dart';

typedef Sample = ({Offset at, double pressure, Duration time});

/// Records what Flutter actually delivers for each pointer, without smoothing it.
class PenLog {
  final strokes = <List<Sample>>[];
  final _open = <int, List<Sample>>{};
  final kinds = <PointerDeviceKind, int>{};
  final _pressures = <double>{};
  final _tilts = <double>{};
  var hovers = 0;
  var buttonsSeen = 0;

  static bool isPen(PointerEvent event) =>
      event.kind == PointerDeviceKind.stylus || event.kind == PointerDeviceKind.invertedStylus;

  /// Zero to one, whatever range the platform reports.
  static double pressureOf(PointerEvent event) {
    final range = event.pressureMax - event.pressureMin;
    return range <= 0 ? 0 : ((event.pressure - event.pressureMin) / range).clamp(0, 1);
  }

  void down(PointerDownEvent event, Offset at) {
    kinds.update(event.kind, (n) => n + 1, ifAbsent: () => 1);
    if (!isPen(event)) return;
    strokes.add(_open[event.pointer] = []);
    _add(event, at);
  }

  void move(PointerMoveEvent event, Offset at) {
    if (_open.containsKey(event.pointer)) _add(event, at);
  }

  void end(PointerEvent event) => _open.remove(event.pointer);

  void hover(PointerHoverEvent event) {
    if (isPen(event)) hovers++;
  }

  bool get penDown => _open.isNotEmpty;

  void _add(PointerEvent event, Offset at) {
    final pressure = pressureOf(event);
    _pressures.add(pressure);
    _tilts.add(event.tilt);
    buttonsSeen |= event.buttons;
    _open[event.pointer]!.add((at: at, pressure: pressure, time: event.timeStamp));
  }

  Report report() {
    final rates = <double>[], gaps = <double>[];
    for (final stroke in strokes) {
      for (var i = 1; i < stroke.length; i++) {
        gaps.add((stroke[i].at - stroke[i - 1].at).distance);
      }
      final time = stroke.isEmpty ? Duration.zero : stroke.last.time - stroke.first.time;
      if (time > const Duration(milliseconds: 100)) {
        rates.add((stroke.length - 1) / (time.inMicroseconds / 1e6));
      }
    }
    final report = Report('Pen')
      ..add('touches by kind', kinds.map((kind, n) => MapEntry(kind.name, n)))
      ..add('strokes', strokes.length)
      ..add('samples per second', 'median ${percentile(rates, 50).round()}, best ${percentile(rates, 100).round()}')
      ..add(
        'gap between samples',
        'median ${percentile(gaps, 50).toStringAsFixed(1)}, '
            '99th percentile ${percentile(gaps, 99).toStringAsFixed(1)} logical px',
      )
      ..add('different pressures seen', _pressures.length)
      ..add(
        'pressure range',
        _pressures.isEmpty
            ? 'none'
            : '${_pressures.reduce(min).toStringAsFixed(3)} to ${_pressures.reduce(max).toStringAsFixed(3)}',
      )
      ..add('tilt changes seen', _tilts.length > 1)
      ..add('hover events', hovers)
      ..add('buttons mask seen', buttonsSeen);
    return report;
  }
}
