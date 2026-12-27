import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/annotation.dart';

import '../ui/library_harness.dart';
import 'ebook_robot.dart';

/// The words of the app around an e-book. A widget test has no web view, so
/// the page is a picture of the real one, taken in Chromium with the look the
/// app asked for: see pages/README.md.
///
/// Compared on Linux only, where CI draws them. After a deliberate change:
/// `flutter test --update-goldens test/reader/ebook_golden_test.dart`
void main() {
  for (final brightness in Brightness.values) {
    final theme = brightness.name;
    for (final (shape, size, variant) in [
      ('wide', const Size(1360, 900), onWindows),
      ('phone', phone, onAndroid),
    ]) {
      testWidgets('$shape, $theme', (tester) async {
        final picture = File('test/reader/pages/${shape}_$theme.png');
        final reader = EbookRobot(
          tester,
          picture: picture.existsSync() ? FileImage(picture) : null,
        );
        await reader.open(size: size, brightness: brightness, pixelRatio: 2);
        if (Platform.environment['EBOOK_LOOKS'] case final folder?) {
          File('$folder/${shape}_$theme.json').writeAsStringSync(
            jsonEncode(reader.page.callsOf('setLook').last.single),
          );
        }
        final mark = reader.annotations.highlight([
          (
            text: 'Read not to contradict and confute',
            anchor: const EpubAnchor(cfi: EbookRobot.phraseCfi),
          ),
        ], HighlightColor.ochre).single;
        reader.annotations.setNote(mark.id, 'Suspend the verdict, then look.');
        reader.page.say('placed', {'id': mark.id, 'page': 9});
        final boxes = File('test/reader/pages/boxes.json');
        final box =
            (jsonDecode(boxes.readAsStringSync()) as Map)['${shape}_$theme'];
        reader
          ..move(page: 9, cfi: 'epubcfi(/6/6!/4/44)', offset: 0.4, entry: 2)
          ..page.say('pressed', {'id': mark.id, 'box': box});
        await reader.rest();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/ebook_${shape}_$theme.png'),
        );
        await reader.key('Escape');
        reader.page.say('cleared', {});
        await reader.rest();
        await reader.press('text');
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/ebook_${shape}_text_$theme.png'),
        );
        await reader.close();
      }, variant: variant);
    }
  }
}
