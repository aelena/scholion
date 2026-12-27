import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../../data/ink.dart';

/// Reads handwriting with what the system brings along, on the device itself.
/// Only Windows has something that fits the licence of the app: see
/// docs/decisions/handwriting.md. Elsewhere there are no [languages].
abstract final class Handwriting {
  static const _channel = MethodChannel(
    'io.github.aelena.scholion/handwriting',
  );

  /// How long the system may take before it counts as reading nothing.
  static const patience = Duration(seconds: 20);

  /// The recognisers for the languages that the user has installed.
  static Future<List<String>> languages() async {
    try {
      return await _channel
              .invokeListMethod<String>('languages')
              .timeout(patience) ??
          const [];
    } on TimeoutException {
      return const [];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  /// The words in [strokes], or null when there are none to be read.
  ///
  /// The [aspect] is the height of the page in widths before it is turned, and
  /// [quarters] is how often it is turned clockwise, because only upright
  /// writing can be read.
  static Future<String?> read(
    List<InkStroke> strokes, {
    required double aspect,
    required int quarters,
  }) async {
    try {
      return await _channel
          .invokeMethod<String>('read', [
            for (final stroke in strokes) _upright(stroke, aspect, quarters),
          ])
          .timeout(patience);
    } on TimeoutException {
      return null;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// A page of A4, which Windows measures in 96ths of an inch.
  static const _pageWidth = 794.0;

  static Float64List _upright(InkStroke stroke, double aspect, int quarters) {
    final out = Float64List(stroke.points.length * 3);
    for (final (index, point) in stroke.points.indexed) {
      final (x, y) = (point.x, point.y * aspect);
      final (across, down) = switch (quarters % 4) {
        1 => (aspect - y, x),
        2 => (1 - x, aspect - y),
        3 => (y, 1 - x),
        _ => (x, y),
      };
      out[index * 3] = across * _pageWidth;
      out[index * 3 + 1] = down * _pageWidth;
      out[index * 3 + 2] = point.pressure;
    }
    return out;
  }
}
