import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:risk_checks/pen_log.dart';

void main() {
  test('normalises Windows pressure and counts samples per second', () {
    final log = PenLog();
    log.down(
      const PointerDownEvent(
        pointer: 1,
        kind: PointerDeviceKind.stylus,
        pressure: 0,
        pressureMin: 0,
        pressureMax: 1024,
      ),
      Offset.zero,
    );
    for (var i = 1; i <= 24; i++) {
      log.move(
        PointerMoveEvent(
          pointer: 1,
          kind: PointerDeviceKind.stylus,
          timeStamp: Duration(microseconds: i * 1000000 ~/ 120),
          pressure: i * 32,
          pressureMin: 0,
          pressureMax: 1024,
        ),
        Offset(i * 2, 0),
      );
    }
    log.end(const PointerUpEvent(pointer: 1));
    final text = log.report().toString();
    expect(text, contains('median 120, best 120'));
    expect(text, contains('different pressures seen: 25'));
    expect(text, contains('pressure range: 0.000 to 0.750'));
    expect(text, contains('median 2.0'));
  });

  test('a finger is counted but never draws', () {
    final log = PenLog()..down(const PointerDownEvent(pointer: 2), Offset.zero);
    expect(log.strokes, isEmpty);
    expect(log.report().toString(), contains('touches by kind: {touch: 1}'));
  });
}
