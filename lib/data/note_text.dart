import 'dart:math' as math;

/// The name of a note without a title.
const untitled = 'Untitled';

/// `[[target]]`, `[[target|title]]` or `[[target|title|other words]]`.
///
/// In a stored note the target is a note's id, so a link survives renaming.
/// The title behind it is what the note was called when the link was written,
/// for other apps and for when that note is gone. While the user writes, the
/// target is the title itself, with other words behind it if they want some.
final noteLinkPattern = RegExp(
  r'\[\[([^\[\]|\n]+)(?:\|([^\[\]|\n]*))?(?:\|([^\[\]|\n]*))?\]\]',
);

final _noteId = RegExp(r'^z_[0-9A-Z]{26}$');

bool isNoteId(String target) => _noteId.hasMatch(target);

/// The notes a stored [body] links to.
Set<String> linkedIn(String body) => {
  for (final link in noteLinkPattern.allMatches(body))
    if (isNoteId(link[1]!)) link[1]!,
};

/// What a reader sees of a link.
String wordsOf(Match link, {String? title}) {
  if (link[3] case final words? when words.trim().isNotEmpty) return words;
  if (title != null) return title;
  final second = link[2]?.trim() ?? '';
  return second.isEmpty ? link[1]! : second;
}

/// A stored [body] with its links as plain words.
String withoutLinks(String body, {String? Function(String id)? titleOf}) =>
    body.replaceAllMapped(
      noteLinkPattern,
      (link) => wordsOf(link, title: titleOf?.call(link[1]!)),
    );

/// A stored [body] in which the links to the note [id] are plain words.
String withoutLinksTo(String body, String id, {String? title}) =>
    body.replaceAllMapped(
      noteLinkPattern,
      (link) => link[1] == id ? wordsOf(link, title: title) : link[0]!,
    );

final _marksUp = RegExp(r'(^|\n)[ \t]*(#{1,6} |> ?|[-*+] |\d+[.)] )|[*`~]+');

/// The first words of a stored [body], on one line.
String excerptOf(String body, {String? Function(String id)? titleOf}) =>
    withoutLinks(body, titleOf: titleOf)
        .replaceAllMapped(_marksUp, (mark) => mark[1] ?? '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

/// A [title] as it can stand between the brackets of a link.
String linkableTitle(String title) {
  final plain = title.replaceAll(RegExp(r'[\[\]|\s]+'), ' ').trim();
  return plain.isEmpty ? untitled : plain;
}

/// The names of notes while one note is being written, where links show titles
/// instead of ids.
class LinkNames {
  LinkNames({required this.titleOf, required this.find});

  /// The title of a note, or null when it is gone.
  final String? Function(String id) titleOf;

  /// The note with exactly this title, or null.
  final String? Function(String title) find;

  final _ids = <String, String>{};
  static String _key(String name) => name.trim().toLowerCase();

  /// What to write between the brackets for the note [id]. A second note with
  /// the same title gets a number, so that each link finds its own way back.
  String nameOf(String id, String title) {
    final plain = linkableTitle(title);
    for (var number = 1; ; number++) {
      final name = number == 1 ? plain : '$plain ($number)';
      if (_ids.putIfAbsent(_key(name), () => id) == id) return name;
    }
  }

  String? idOf(String name) => _ids[_key(name)] ?? find(name.trim());

  /// A stored body as the user edits it.
  String toEditor(String body) =>
      body.replaceAllMapped(noteLinkPattern, (link) {
        final id = link[1]!;
        if (!isNoteId(id)) return link[0]!;
        final name = nameOf(id, titleOf(id) ?? link[2] ?? '');
        return switch (link[3]) {
          final words? when words.isNotEmpty => '[[$name|$words]]',
          _ => '[[$name]]',
        };
      });

  /// What the user wrote, as it is stored. A name that no note has yet stays as
  /// it is.
  String toStored(String text) =>
      text.replaceAllMapped(noteLinkPattern, (link) {
        if (isNoteId(link[1]!)) return link[0]!;
        final id = idOf(link[1]!);
        if (id == null) return link[0]!;
        final title = linkableTitle(titleOf(id) ?? link[1]!);
        return switch (link[2]) {
          final words? when words.isNotEmpty => '[[$id|$title|$words]]',
          _ => '[[$id|$title]]',
        };
      });
}

/// The start of a link that is being typed just before [caret]: where its words
/// begin, and the words so far. Null when there is none.
({int start, String words})? openLinkAt(String text, int caret) {
  if (caret < 2 || caret > text.length) return null;
  final start = text.lastIndexOf('[[', caret - 2);
  if (start < 0) return null;
  final words = text.substring(start + 2, caret);
  return words.contains(RegExp(r'[\[\]|\n]'))
      ? null
      : (start: start + 2, words: words);
}

/// Where in [source] the letter is that stands at [offset] of [shown], which is
/// a part of it without its markup. A good guess, for putting the caret where
/// the user pressed.
int sourceOffset(String source, String shown, int offset) {
  final at = offset.clamp(0, shown.length);
  for (final length in const [24, 12, 6, 3]) {
    final before = shown.substring(math.max(0, at - length), at);
    if (before.length == length) {
      final found = source.indexOf(before);
      if (found >= 0) return found + length;
    }
    final after = shown.substring(at, math.min(shown.length, at + length));
    if (after.length == length) {
      final found = source.indexOf(after);
      if (found >= 0) return found;
    }
  }
  final whole = shown.isEmpty ? -1 : source.indexOf(shown);
  return whole < 0 ? source.length : whole + at;
}
