import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/note_formatting.dart';

/// `|` stands for the caret, or for both ends of the selection.
Edited _read(String marked) {
  final start = marked.indexOf('|');
  final end = marked.lastIndexOf('|');
  return (
    text: marked.replaceAll('|', ''),
    start: start,
    end: start == end ? start : end - 1,
  );
}

String _show(Edited it) => it.start == it.end
    ? it.text.replaceRange(it.start, it.start, '|')
    : it.text
          .replaceRange(it.end, it.end, '|')
          .replaceRange(it.start, it.start, '|');

void main() {
  test('marks go around the selection and away again', () {
    for (final (mark, before, after) in [
      ('**', 'To |weigh| it', 'To **|weigh|** it'),
      ('**', 'To| weigh |it', 'To **|weigh|** it'),
      ('**', 'To **|weigh|** it', 'To |weigh| it'),
      ('**', 'To |**weigh**| it', 'To |weigh| it'),
      ('*', 'To **|weigh|** it', 'To ***|weigh|*** it'),
      ('*', 'To ***|weigh|*** it', 'To **|weigh|** it'),
      ('**', 'To ***|weigh|*** it', 'To *|weigh|* it'),
      ('*', 'To |*weigh*| it', 'To |weigh| it'),
      ('**', 'To |', 'To **|**'),
      ('**', 'To **|**', 'To |'),
    ]) {
      final it = _read(before);
      expect(
        _show(toggleAround(it.text, it.start, it.end, mark)),
        after,
        reason: '$mark on $before',
      );
    }
  });

  test('lines become headings, lists and quotes, and plain again', () {
    for (final (kind, before, after) in [
      (LineKind.heading, 'a\nwei|gh\nb', 'a\n## wei|gh\nb'),
      (LineKind.heading, 'a\n## wei|gh\nb', 'a\nwei|gh\nb'),
      (LineKind.quote, '- wei|gh', '> wei|gh'),
      (LineKind.list, '|', '- |'),
      (LineKind.list, '- |', '|'),
      (LineKind.list, 'o|ne\n\ntw|o', '- o|ne\n\n- tw|o'),
      (LineKind.list, '- o|ne\n- tw|o', 'o|ne\ntw|o'),
      (LineKind.heading, '|## a', '|a'),
    ]) {
      final it = _read(before);
      expect(
        _show(toggleLines(it.text, it.start, it.end, kind)),
        after,
        reason: '$kind on $before',
      );
    }
  });

  test('Enter goes on with a list, and ends it', () {
    for (final (before, after) in [
      ('- one|', '- one\n- |'),
      ('- one|two', '- one\n- |two'),
      ('  9. one|', '  9. one\n  10. |'),
      ('> one|', '> one\n> |'),
      ('- one\n- |', '- one\n|'),
      ('plain|', null),
      ('|- one', null),
    ]) {
      final it = _read(before);
      final next = continueLine(it.text, it.start);
      expect(next == null ? null : _show(next), after, reason: before);
    }
  });
}
