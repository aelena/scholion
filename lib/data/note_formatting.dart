import 'dart:math' as math;

/// A text and what is selected in it.
typedef Edited = ({String text, int start, int end});

/// What a line can be, besides plain.
enum LineKind {
  heading('## '),
  list('- '),
  quote('> ');

  const LineKind(this.mark);

  /// What the user finds in front of such a line.
  final String mark;
}

final _lineMark = RegExp(r'^[ \t]*(?:(#{1,6}[ \t]+)|([-*+][ \t]+)|(>[ \t]?))');

/// Puts [mark], such as `**`, around the selection, or takes it away again.
Edited toggleAround(String text, int start, int end, String mark) {
  final length = mark.length;
  // A space next to a mark would stop it from being one.
  while (start < end && text[start].trim().isEmpty) {
    start++;
  }
  while (end > start && text[end - 1].trim().isEmpty) {
    end--;
  }
  final inside = text.substring(start, end);
  if (inside.length >= 2 * length &&
      _isMarked(inside, 0, inside.length - length, mark)) {
    final bare = inside.substring(length, inside.length - length);
    return (
      text: text.replaceRange(start, end, bare),
      start: start,
      end: start + bare.length,
    );
  }
  if (start >= length && _isMarked(text, start - length, end, mark)) {
    return (
      text: text.replaceRange(start - length, end + length, inside),
      start: start - length,
      end: end - length,
    );
  }
  return (
    text: text.replaceRange(start, end, '$mark$inside$mark'),
    start: start + length,
    end: end + length,
  );
}

/// Whether [mark] stands at both places. One star beside another belongs to
/// `**`, unless there are three.
bool _isMarked(String text, int before, int after, String mark) {
  if (!text.startsWith(mark, before) || !text.startsWith(mark, after)) {
    return false;
  }
  if (mark.length > 1) return true;
  int run(int at) {
    var (from, to) = (at, at + 1);
    while (from > 0 && text[from - 1] == mark) {
      from--;
    }
    while (to < text.length && text[to] == mark) {
      to++;
    }
    return to - from;
  }

  return run(before).isOdd && run(after).isOdd;
}

/// Makes every selected line of this [kind], or plain when all of them are.
Edited toggleLines(String text, int start, int end, LineKind kind) {
  final from = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
  final next = text.indexOf('\n', end);
  final to = next < 0 ? text.length : next;
  final lines = text.substring(from, to).split('\n');
  final counted = lines.length == 1
      ? lines
      : lines.where((line) => line.trim().isNotEmpty);
  final isOn = counted.every((line) => _kindOf(line) == kind);
  final changed = [
    for (final line in lines)
      if (line.trim().isEmpty && lines.length > 1)
        line
      else
        '${isOn ? '' : kind.mark}${line.replaceFirst(_lineMark, '')}',
  ];
  // The caret stays with its letter.
  final first = changed.first.length - lines.first.length;
  final all = changed.join('\n');
  final total = all.length - (to - from);
  final newStart = math.max(from, start + first);
  return (
    text: text.replaceRange(from, to, all),
    start: newStart,
    end: math.max(newStart, end + total),
  );
}

LineKind? _kindOf(String line) => switch (_lineMark.firstMatch(line)) {
  null => null,
  final mark when mark[1] != null => LineKind.heading,
  final mark when mark[2] != null => LineKind.list,
  _ => LineKind.quote,
};

final _continued = RegExp(r'^([ \t]*)(?:([-*+])|(\d{1,9})([.)])|(>))([ \t]+)');

/// What Enter does at [caret] in a list or a quote: it goes on with the next
/// entry, or ends it when the entry is empty. Null for a plain new line.
Edited? continueLine(String text, int caret) {
  final from = caret == 0 ? 0 : text.lastIndexOf('\n', caret - 1) + 1;
  final next = text.indexOf('\n', caret);
  final line = text.substring(from, next < 0 ? text.length : next);
  final mark = _continued.firstMatch(line);
  if (mark == null || caret < from + mark.end) return null;
  if (line.substring(mark.end).trim().isEmpty) {
    return (
      text: text.replaceRange(from, from + line.length, ''),
      start: from,
      end: from,
    );
  }
  final own = mark[2] ?? mark[5] ?? '${int.parse(mark[3]!) + 1}${mark[4]}';
  final added = '\n${mark[1]}$own${mark[6]}';
  final at = caret + added.length;
  return (text: text.replaceRange(caret, caret, added), start: at, end: at);
}
