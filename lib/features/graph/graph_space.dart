import 'dart:math' as math;
import 'dart:ui';

/// Keeps what is drawn from standing on top of each other.
class GraphSpace {
  GraphSpace({required this.gap});

  /// Kept free around everything.
  final double gap;

  static const _cell = 128.0;
  static const _step = 12.0;
  static const _directions = 16;

  final _cells = <(int, int), List<Rect>>{};

  Iterable<(int, int)> _cellsOf(Rect rect) sync* {
    for (var x = (rect.left / _cell).floor(); x * _cell < rect.right; x++) {
      for (var y = (rect.top / _cell).floor(); y * _cell < rect.bottom; y++) {
        yield (x, y);
      }
    }
  }

  void take(Rect rect) {
    for (final cell in _cellsOf(rect)) {
      (_cells[cell] ??= []).add(rect);
    }
  }

  bool isFree(Rect rect) {
    final wide = rect.inflate(gap);
    return !_cellsOf(wide).any(
      (cell) => _cells[cell]?.any((taken) => taken.overlaps(wide)) ?? false,
    );
  }

  /// How far it is from [point] to the nearest thing, up to [most].
  double room(Offset point, double most) {
    var least = most;
    final around = Rect.fromCircle(center: point, radius: most);
    for (final cell in _cellsOf(around)) {
      for (final taken in _cells[cell] ?? const <Rect>[]) {
        final near = Offset(
          point.dx.clamp(taken.left, taken.right),
          point.dy.clamp(taken.top, taken.bottom),
        );
        least = math.min(least, (near - point).distance);
      }
    }
    return least;
  }

  /// Takes the free place for something of [size] that is nearest to [ideal],
  /// and returns it. Always looks around in the same order.
  Rect settle(Offset ideal, Size size) {
    Rect at(Offset center) =>
        Rect.fromCenter(center: center, width: size.width, height: size.height);
    var found = at(ideal);
    for (var ring = 1; !isFree(found); ring++) {
      for (var i = 0; i < _directions; i++) {
        final angle = i * 2 * math.pi / _directions;
        found = at(ideal + Offset.fromDirection(angle, ring * _step));
        if (isFree(found)) break;
      }
    }
    take(found);
    return found;
  }
}

/// A number from 0 up to 1 that is always the same for [text]. The hash codes
/// of the language can differ from one start of the app to the next.
double steadyNumber(String text) {
  var hash = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  // The last letters would hardly change the upper bits.
  hash ^= hash >> 15;
  hash = (hash * 0x2c1b3c6d) & 0xffffffff;
  hash ^= hash >> 12;
  return hash / 0x100000000;
}
