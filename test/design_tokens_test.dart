import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/design/tokens.dart';

double _contrast(Color a, Color b) {
  final (la, lb) = (a.computeLuminance(), b.computeLuminance());
  return la > lb ? (la + 0.05) / (lb + 0.05) : (lb + 0.05) / (la + 0.05);
}

void main() {
  for (final (name, c) in [
    ('light', AppColors.light),
    ('dark', AppColors.dark),
  ]) {
    test('text is legible in the $name theme', () {
      for (final text in [c.ink, c.inkSoft, c.inkFaint, c.accent]) {
        expect(_contrast(text, c.paper), greaterThanOrEqualTo(4.5));
      }
      expect(_contrast(c.ink, c.wash), greaterThanOrEqualTo(4.5));
      expect(_contrast(c.ink, c.selection), greaterThanOrEqualTo(4.5));
      for (final color in HighlightColor.values) {
        final wash = c.markWashes.of(color);
        // Light pages are white with black letters, darkened by the wash.
        final (letters, page) = name == 'light'
            ? (const Color(0xFF000000), wash)
            : (Color.alphaBlend(wash, c.ink), Color.alphaBlend(wash, c.paper));
        expect(_contrast(letters, page), greaterThanOrEqualTo(4.5));
      }
    });
  }

  test('widgets take colours and type sizes from the tokens', () {
    final literal = RegExp(
      r'Color\(0x|\bColors\.(?!transparent)|fontSize:|fontFamily:|'
      r'EdgeInsets\.\w+\([^)]*\b[1-9]\d*(\.\d+)?\b',
    );
    for (final file in Directory('lib/ui').listSync(recursive: true)) {
      if (file is File) {
        expect(
          literal.allMatches(file.readAsStringSync()).map((m) => m[0]),
          isEmpty,
          reason: file.path,
        );
      }
    }
  });
}
