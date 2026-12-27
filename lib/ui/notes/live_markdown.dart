import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/note_formatting.dart';
import '../../data/note_text.dart';
import '../../design/tokens.dart';

/// Shows Markdown as it will read while it is being written. The marks
/// themselves are only seen in the line that has the caret.
class LiveMarkdownController extends TextEditingController {
  LiveMarkdownController(String text) : super(text: text);

  void change(Edited Function(String text, int start, int end) edit) {
    final at = selection;
    final edited = edit(
      text,
      at.isValid ? at.start : text.length,
      at.isValid ? at.end : text.length,
    );
    value = TextEditingValue(
      text: edited.text,
      selection: TextSelection(
        baseOffset: edited.start,
        extentOffset: edited.end,
      ),
    );
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final looks = _Looks(AppColors.of(context));
    final composing = withComposing && value.isComposingRangeValid
        ? value.composing
        : TextRange.empty;
    final spans = <InlineSpan>[];
    String? fence;
    var from = 0;
    for (final line in text.split('\n')) {
      final to = from + line.length;
      final hasCaret =
          selection.isValid && selection.start <= to && selection.end >= from;
      final parts = <_Part>[];
      final fenced = _fence.firstMatch(line)?[1];
      if (fence != null) {
        parts.add((from: 0, to: line.length, style: looks.code));
        if (fenced != null &&
            fenced.startsWith(fence) &&
            line.trim() == fenced) {
          fence = null;
        }
      } else if (fenced != null) {
        fence = fenced;
        parts.add((from: 0, to: line.length, style: looks.code));
      } else {
        looks.read(line, parts, hidesMarks: !hasCaret);
      }
      if (composing.isValid && composing.start < to && composing.end > from) {
        parts.add((
          from: (composing.start - from).clamp(0, line.length),
          to: (composing.end - from).clamp(0, line.length),
          style: _Looks.underlined,
        ));
      }
      _cut(line, parts, spans);
      from = to + 1;
      if (from <= text.length) spans.add(const TextSpan(text: '\n'));
    }
    return TextSpan(style: style, children: spans);
  }

  static final _fence = RegExp(r'^ {0,3}(`{3,}|~{3,})');

  /// Cuts [line] wherever a part starts or ends, and puts the styles together.
  static void _cut(String line, List<_Part> parts, List<InlineSpan> spans) {
    if (line.isEmpty) return;
    final places = {
      0,
      line.length,
      for (final part in parts) ...[part.from, part.to],
    }.toList()..sort();
    for (var i = 0; i + 1 < places.length; i++) {
      final (from, to) = (places[i], places[i + 1]);
      TextStyle? style;
      for (final part in parts) {
        if (part.from <= from && part.to >= to) {
          style = style?.merge(part.style) ?? part.style;
        }
      }
      spans.add(TextSpan(text: line.substring(from, to), style: style));
    }
  }
}

typedef _Part = ({int from, int to, TextStyle style});

class _Looks {
  _Looks(this.colors);

  final AppColors colors;

  static const underlined = TextStyle(decoration: TextDecoration.underline);

  /// Every letter has to stay in the text, so a mark that is not to be seen
  /// takes up no room instead.
  static final _hidden = AppType.hiddenMark.copyWith(color: Colors.transparent);
  late final _faint = TextStyle(color: colors.inkFaint);
  late final code = AppType.noteCode.copyWith(
    height: null,
    color: colors.inkSoft,
  );
  late final _link = TextStyle(
    decoration: TextDecoration.underline,
    decorationColor: colors.lineStrong,
  );
  static const _strong = TextStyle(fontWeight: FontWeight.w500);
  static const _emphasis = TextStyle(fontStyle: FontStyle.italic);
  static const _struck = TextStyle(decoration: TextDecoration.lineThrough);

  static final _heading = RegExp(r'^ {0,3}(#{1,6})[ \t]+');
  static final _quote = RegExp(r'^ {0,3}(?:>[ \t]?)+');
  static final _entry = RegExp(r'^[ \t]*(?:[-*+]|\d{1,9}[.)])[ \t]+');
  static final _code = RegExp(r'(`+)([^`]+)\1(?!`)');
  static final _webLink = RegExp(r'!?\[([^\[\]]+)\](\([^()\s]+\))');
  static final _address = RegExp(r'(?:https?://|www\.)[^\s<>]*[^\s<>.,;:!?)]');

  /// Most marks first, so that `**` is never taken for two `*`.
  static final _inline = [
    (RegExp(r'(\*\*\*|___)(?=\S)(.+?)(?<=\S)\1'), _strong.merge(_emphasis)),
    (RegExp(r'(\*\*|__)(?=\S)(.+?)(?<=\S)\1'), _strong),
    (RegExp(r'(~~)(?=\S)(.+?)(?<=\S)\1'), _struck),
    (RegExp(r'(?<![\w*])(\*)(?=[^\s*])(.+?)(?<=[^\s*])\1(?!\*)'), _emphasis),
    (RegExp(r'(?<![\w_])(_)(?=[^\s_])(.+?)(?<=[^\s_])\1(?![\w_])'), _emphasis),
  ];

  void read(String line, List<_Part> parts, {required bool hidesMarks}) {
    final mark = hidesMarks ? _hidden : _faint;
    final marks = <_Part>[];
    // The letters that are done with, so nothing in them counts again.
    final rest = line.split('');
    void take(int from, int to) => rest.fillRange(from, to, ' ');
    void hide(int from, int to) {
      marks.add((from: from, to: to, style: mark));
      take(from, to);
    }

    if (_heading.firstMatch(line) case final heading?) {
      parts.add((
        from: 0,
        to: line.length,
        style: heading[1]!.length <= 2 ? AppType.bookTitle : _strong,
      ));
      hide(0, heading.end);
    } else if (_quote.firstMatch(line) case final quote?) {
      // Without its mark it would look like any other line.
      parts
        ..add((from: 0, to: line.length, style: _emphasis))
        ..add((from: 0, to: quote.end, style: _faint));
      take(0, quote.end);
    } else if (_entry.firstMatch(line) case final entry?) {
      parts.add((from: 0, to: entry.end, style: _faint));
      take(0, entry.end);
    }

    for (final match in _code.allMatches(rest.join())) {
      final length = match[1]!.length;
      parts.add((from: match.start, to: match.end, style: code));
      hide(match.start, match.start + length);
      hide(match.end - length, match.end);
      take(match.start, match.end);
    }
    for (final link in noteLinkPattern.allMatches(rest.join())) {
      parts.add((from: link.start + 2, to: link.end - 2, style: _link));
      hide(link.start, link.start + 2);
      // Other words stand for the title in front of them.
      final words = link[2];
      if (words != null && words.trim().isNotEmpty && link[3] == null) {
        hide(link.start + 2, link.end - 2 - words.length);
      }
      hide(link.end - 2, link.end);
      take(link.start, link.end);
    }
    for (final link in _webLink.allMatches(rest.join())) {
      final end = link.end - link[2]!.length - 1;
      final start = end - link[1]!.length;
      parts.add((from: start, to: end, style: _link));
      hide(link.start, start);
      hide(end, link.end);
    }
    for (final address in _address.allMatches(rest.join())) {
      parts.add((from: address.start, to: address.end, style: _link));
      take(address.start, address.end);
    }
    for (final (pattern, style) in _inline) {
      for (final match in pattern.allMatches(rest.join())) {
        final length = match[1]!.length;
        parts.add((
          from: match.start + length,
          to: match.end - length,
          style: style,
        ));
        hide(match.start, match.start + length);
        hide(match.end - length, match.end);
      }
    }
    // Last, so that nothing makes them visible again.
    parts.addAll(marks);
  }
}

/// Goes on with a list or a quote when the user presses Enter in it.
class ContinueLines extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final at = oldValue.selection;
    if (!at.isValid || !at.isCollapsed) return newValue;
    final caret = at.start;
    final isEnter =
        newValue.text.length == oldValue.text.length + 1 &&
        newValue.selection.isCollapsed &&
        newValue.selection.start == caret + 1 &&
        newValue.text[caret] == '\n' &&
        newValue.text == oldValue.text.replaceRange(caret, caret, '\n');
    final next = isEnter ? continueLine(oldValue.text, caret) : null;
    if (next == null) return newValue;
    return TextEditingValue(
      text: next.text,
      selection: TextSelection.collapsed(offset: next.start),
    );
  }
}
