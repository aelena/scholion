import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:scholion/data/ink.dart';
import 'package:scholion/features/reading/handwriting.dart';

/// Asks the recogniser of the running system. A PC without one for any
/// language reads nothing, and must say so without failing.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Capital letters as straight lines, in a box of 4 by 6.
  const letters = {
    'H': [
      [(0, 0), (0, 6)],
      [(4, 0), (4, 6)],
      [(0, 3), (4, 3)],
    ],
    'E': [
      [(4, 0), (0, 0), (0, 6), (4, 6)],
      [(0, 3), (3, 3)],
    ],
    'T': [
      [(0, 0), (4, 0)],
      [(2, 0), (2, 6)],
    ],
  };

  /// Writes [word] on a page twice as high as wide.
  List<InkStroke> write(String word) => [
    for (final (index, letter) in word.split('').indexed)
      for (final corners in letters[letter]!)
        InkStroke(
          points: [
            for (var i = 1; i < corners.length; i++)
              for (var step = 0; step <= 10; step++)
                (
                  x:
                      0.2 +
                      0.01 *
                          (index * 5.5 +
                              corners[i - 1].$1 +
                              (corners[i].$1 - corners[i - 1].$1) * step / 10),
                  y:
                      0.2 +
                      0.005 *
                          (corners[i - 1].$2 +
                              (corners[i].$2 - corners[i - 1].$2) * step / 10),
                  pressure: 0.5,
                  millis: 0,
                ),
          ],
        ),
  ];

  testWidgets('reads what was written', (tester) async {
    // Each answer on its own line, so that the log shows what does not answer.
    final watch = Stopwatch()..start();
    final languages = await Handwriting.languages();
    debugPrint('Handwriting languages: $languages (${watch.elapsed})');
    final read = await Handwriting.read(write('THE'), aspect: 2, quarters: 0);
    debugPrint('Handwriting read: $read (${watch.elapsed})');
    // Right after an answer Windows once crashed the app, and once lost the
    // next reading.
    final again = [
      for (var i = 0; i < 100; i++)
        await Handwriting.read(write('HE'), aspect: 2, quarters: 0),
    ];
    debugPrint('Handwriting read again: $again (${watch.elapsed})');
    // Longer than the recognisers are held in windows/handwriting/handwriting.cpp.
    await tester.pump(const Duration(seconds: 8));
    if (languages.isEmpty) return expect(read, isNull);
    expect(read?.toLowerCase(), 'the');
    expect(again.map((words) => words?.toLowerCase()), everyElement('he'));
  }, skip: !Platform.isWindows);
}
