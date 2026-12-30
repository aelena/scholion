import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../data/ink.dart';

/// Reads handwriting with what the system brings along, on the device itself.
/// Only Windows has something that fits the licence of the app: see
/// docs/decisions/handwriting.md. Elsewhere there are no [languages].
abstract final class Handwriting {
  /// How long the system may take before it counts as reading nothing.
  static const patience = Duration(seconds: 20);

  /// What does the reading, or null where nothing can.
  @visibleForTesting
  static HandwritingRecogniser? recogniser = _WindowsRecogniser.load();

  /// The recognisers for the languages that the user has installed.
  static Future<List<String>> languages() async =>
      await recogniser?.languages().timeout(
        patience,
        onTimeout: () => const [],
      ) ??
      const [];

  /// The words in [strokes], or null when there are none to be read.
  ///
  /// The [aspect] is the height of the page in widths before it is turned, and
  /// [quarters] is how often it is turned clockwise, because only upright
  /// writing can be read.
  static Future<String?> read(
    List<InkStroke> strokes, {
    required double aspect,
    required int quarters,
  }) async => await recogniser
      ?.read([for (final stroke in strokes) _upright(stroke, aspect, quarters)])
      .timeout(patience, onTimeout: () => null);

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

/// Reads strokes, each with x, y and pressure for every point, in 96ths of an
/// inch.
abstract interface class HandwritingRecogniser {
  Future<List<String>> languages();
  Future<String?> read(List<Float64List> strokes);
}

typedef _Done = Pointer<NativeFunction<Void Function(Pointer<Utf8>)>>;

/// The library of windows/handwriting, which stands beside the program.
final class _WindowsRecogniser implements HandwritingRecogniser {
  _WindowsRecogniser(DynamicLibrary library)
    : _languages = library
          .lookupFunction<Void Function(_Done), void Function(_Done)>(
            'scholion_handwriting_languages',
          ),
      _read = library
          .lookupFunction<
            Void Function(Pointer<Double>, Pointer<Int32>, Int32, _Done),
            void Function(Pointer<Double>, Pointer<Int32>, int, _Done)
          >('scholion_handwriting_read'),
      _free = library
          .lookupFunction<
            Void Function(Pointer<Utf8>),
            void Function(Pointer<Utf8>)
          >('scholion_handwriting_free');

  /// Null when the library is not there, or Windows refuses to load it: the app
  /// works without it.
  static _WindowsRecogniser? load() {
    if (!Platform.isWindows) return null;
    try {
      return _WindowsRecogniser(
        DynamicLibrary.open(
          p.join(
            p.dirname(Platform.resolvedExecutable),
            'scholion_handwriting.dll',
          ),
        ),
      );
    } on ArgumentError {
      return null;
    }
  }

  final void Function(_Done) _languages;
  final void Function(Pointer<Double>, Pointer<Int32>, int, _Done) _read;
  final void Function(Pointer<Utf8>) _free;

  @override
  Future<List<String>> languages() async =>
      (await _answer(_languages))?.split('\n') ?? const [];

  @override
  Future<String?> read(List<Float64List> strokes) => _answer(
    (done) => using((arena) {
      final counts = arena<Int32>(strokes.length + 1);
      final values = arena<Double>(
        strokes.fold(1, (sum, stroke) => sum + stroke.length),
      );
      var next = 0;
      for (final (index, stroke) in strokes.indexed) {
        counts[index] = stroke.length ~/ 3;
        for (final value in stroke) {
          values[next++] = value;
        }
      }
      // Copies the strokes before it returns.
      _read(values, counts, strokes.length, done);
    }),
  );

  /// What the library answers to [ask], from a thread of its own.
  Future<String?> _answer(void Function(_Done done) ask) {
    final answer = Completer<String?>();
    late final NativeCallable<Void Function(Pointer<Utf8>)> done;
    done = NativeCallable.listener((Pointer<Utf8> text) {
      answer.complete(text == nullptr ? null : text.toDartString());
      if (text != nullptr) _free(text);
      done.close();
    });
    ask(done.nativeFunction);
    return answer.future;
  }
}
