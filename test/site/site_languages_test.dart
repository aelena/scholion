import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The website is written by hand in two languages. A change to one of them
/// has to reach the other.
void main() {
  /// The tags of a page in order, and where each leads, without its words.
  List<String> outline(String path) {
    final page = File(path).readAsStringSync();
    final body = page.substring(page.indexOf('</header>'));
    return [
      for (final tag in RegExp(r'<(\w+)([^>]*)>').allMatches(body))
        // Only the Spanish form says its language.
        if (!tag[2]!.contains('name="lang"'))
          [
            tag[1]!,
            for (final where in RegExp(
              r'(?:href|src|srcset|action|name)="([^"]*)"',
            ).allMatches(tag[2]!))
              where[1]!.replaceAll('../', ''),
          ].join(' '),
    ];
  }

  for (final page in [
    'index.html',
    'privacy.html',
    'signup/sent.html',
    'signup/problem.html',
  ]) {
    test('$page has the same parts in both languages', () {
      expect(outline('site/es/$page'), outline('site/$page'));
    });
  }
}
