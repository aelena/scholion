import 'dart:math';

/// The time part and counter of a hybrid logical clock, which never goes
/// backwards even when the device's own clock does. See docs/SPEC.md, 3.1.
class Hlc {
  const Hlc(this.millis, this.counter, this.deviceId);

  /// Reads `2026-12-27T08:54:00.000Z-0001-devA`.
  factory Hlc.parse(String text) => Hlc(
    DateTime.parse(text.substring(0, 24)).millisecondsSinceEpoch,
    int.parse(text.substring(25, 29), radix: 16),
    text.substring(30),
  );

  final int millis;
  final int counter;
  final String deviceId;

  /// The next value after this one, given the device's clock.
  Hlc next(DateTime now) {
    final millis = now.millisecondsSinceEpoch;
    if (millis > this.millis) return Hlc(millis, 0, deviceId);
    return counter < 0xffff
        ? Hlc(this.millis, counter + 1, deviceId)
        : Hlc(this.millis + 1, 0, deviceId);
  }

  @override
  String toString() {
    final time = DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
    final count = counter.toRadixString(16).padLeft(4, '0');
    return '${time.toIso8601String()}-$count-$deviceId';
  }
}

/// A random name for this device. It holds nothing about the device or owner.
String newDeviceId() {
  const letters = '0123456789abcdefghjkmnpqrstvwxyz';
  final random = Random.secure();
  return [for (var i = 0; i < 10; i++) letters[random.nextInt(letters.length)]]
      .join();
}
