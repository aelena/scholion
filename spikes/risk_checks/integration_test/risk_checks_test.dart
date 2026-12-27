import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:risk_checks/epub_check.dart';
import 'package:risk_checks/pdf_check.dart';

/// Runs on real engines in CI. Results are printed between markers for the decision notes.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // Frames as in the real app, not only when the test pumps.
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('EPUB reader', (tester) async {
    final done = Completer<Map<String, dynamic>>();
    await tester.pumpWidget(MaterialApp(home: EpubCheckPage(onReport: done.complete)));
    final report = await done.future.timeout(const Duration(minutes: 2));
    _show('EPUB', const JsonEncoder.withIndent('  ').convert(report));

    expect(report['error'], isNull);
    // The traps must fire without the policy, or silence with it proves nothing.
    expect((report['withoutPolicy'] as Map)['requests'], contains('image.png'));
    expect((report['withoutPolicy'] as Map)['scriptsRan'], contains('inline'));
    for (final run in ['withPolicy', 'withPolicyAndCleaning']) {
      expect((report[run] as Map)['requests'], isEmpty, reason: run);
      expect((report[run] as Map)['scriptsRan'], isEmpty, reason: run);
    }
    expect((report['withPolicyAndCleaning'] as Map)['chapterStillShown'], isTrue);
    for (final name in ['epub', 'azw3']) {
      final book = report[name] as Map;
      expect(book['selectionEvent'], isTrue, reason: name);
      for (final when in ['Resize', 'Reopen']) {
        expect(book['sameWordsAfter$when'], isTrue, reason: '$name after $when');
      }
      for (final offset in ['offsetPx', 'offsetPxAfterResize', 'offsetPxAfterReopen']) {
        expect(book[offset], lessThan(1.5), reason: '$name $offset');
      }
    }
  });

  for (final (name, open) in [
    ('text', (PdfCheckPageState page) => page.openText()),
    ('scanned', (PdfCheckPageState page) => page.openScanned()),
  ]) {
    testWidgets('PDF, $name', (tester) async {
      final key = GlobalKey<PdfCheckPageState>();
      await tester.pumpWidget(MaterialApp(home: PdfCheckPage(key: key)));
      await open(key.currentState!);
      _show('PDF', '${await key.currentState!.measure()}');
      expect(tester.takeException(), isNull);
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}

void _show(String name, String text) => debugPrintSynchronously('RESULT $name BEGIN\n$text\nRESULT $name END');
