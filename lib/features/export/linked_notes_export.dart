import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../data/deep_link.dart';
import '../../data/note_text.dart';
import '../../data/zettel.dart';
import '../../data/zettel_repository.dart';

/// A note with the passages it cites, ready to be written out.
typedef NoteToExport = ({Zettel note, List<CitedPassage> cited});

typedef TextFile = ({String name, String text});

/// Every note as a Markdown file with YAML front matter. Links between notes
/// become ordinary links between the files, which every Markdown app follows.
/// [bookLabel] names the books of a project, and is null for an unknown one.
List<TextFile> linkedNotesAsFiles(
  List<NoteToExport> notes, {
  String? Function(String bookId)? bookLabel,
}) {
  final names = <String, String>{};
  final taken = <String>{};
  for (final (:note, cited: _) in notes) {
    final plain = safeFileName(note.title);
    var name = plain;
    // Windows and macOS treat `A` and `a` as the same name.
    for (var number = 2; !taken.add(name.toLowerCase()); number++) {
      name = '$plain $number';
    }
    names[note.id] = '$name.md';
  }
  final titles = {
    for (final (:note, cited: _) in notes)
      note.id: note.title.isEmpty ? untitled : note.title,
  };
  return [
    for (final (:note, :cited) in notes)
      (
        name: names[note.id]!,
        text: _markdown(note, cited, names, titles, [
          for (final id in note.books)
            if (bookLabel?.call(id) case final label?) (id: id, label: label),
        ]),
      ),
  ];
}

String _markdown(
  Zettel note,
  List<CitedPassage> cited,
  Map<String, String> names,
  Map<String, String> titles,
  List<({String id, String label})> books,
) {
  String linkTo(String id, String words) =>
      '[${_plain(words)}](${_encoded(names[id]!)})';

  final out = StringBuffer('---\n')
    ..writeln('id: ${note.id}')
    ..writeln('title: ${_yaml(titles[note.id]!)}')
    ..writeln('created: ${note.createdAt}');
  void list(String key, Iterable<String> values) {
    if (values.isEmpty) return;
    out.writeln('$key:');
    for (final value in values) {
      out.writeln('  - ${_yaml(value)}');
    }
  }

  list('tags', note.tags);
  list('sources', [for (final passage in cited) _addressOf(passage)]);
  out
    ..writeln('---')
    ..writeln()
    ..writeln('# ${_plain(titles[note.id]!)}');
  final body = note.body.replaceAllMapped(noteLinkPattern, (link) {
    final id = link[1]!;
    // Not a note yet, so it stays as the user wrote it.
    if (!isNoteId(id)) return link[0]!;
    final words = wordsOf(link, title: titles[id]);
    return names.containsKey(id) ? linkTo(id, words) : words;
  }).trim();
  if (body.isNotEmpty) {
    out
      ..writeln()
      ..writeln(body);
  }
  if (books.isNotEmpty) {
    out
      ..writeln()
      ..writeln('## Books')
      ..writeln();
    for (final (:id, :label) in books) {
      out.writeln('- [${_plain(label)}](${DeepLink(bookId: id)})');
    }
  }
  if (cited.isNotEmpty) {
    out
      ..writeln()
      ..writeln('## From the margin');
    for (final passage in cited) {
      final place = [
        if (passage.authors.isNotEmpty) passage.authors.join(', '),
        passage.bookTitle,
        if (passage.page != null) 'p. ${passage.page}',
      ].join(', ');
      out.writeln();
      if (passage.text.isNotEmpty) {
        out
          ..writeln('> ${_plain(passage.text)}')
          ..writeln('>');
      }
      out.writeln('> [${_plain(place)}](${_addressOf(passage)})');
      if (passage.note case final note?) {
        out
          ..writeln()
          ..writeln(note.trim());
      }
    }
  }
  final links = [
    for (final link in note.links)
      if (names.containsKey(link.to)) link,
  ];
  if (links.isNotEmpty) {
    out
      ..writeln()
      ..writeln('## Linked notes')
      ..writeln();
    for (final link in links) {
      out.writeln(
        '- ${link.relation.label}: ${linkTo(link.to!, titles[link.to]!)}',
      );
    }
  }
  return '$out';
}

/// Brackets would end the address of a link too soon.
String _encoded(String name) =>
    Uri.encodeComponent(name).replaceAll('(', '%28').replaceAll(')', '%29');

String _addressOf(CitedPassage passage) =>
    '${DeepLink(bookId: passage.bookId, annotationId: passage.annotationId)}';

/// A JSON string is also a YAML one, whatever is in it.
String _yaml(String text) => jsonEncode(text);

/// Titles and quotes must not turn into headings, lists or links.
String _plain(String text) => text
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim()
    .replaceAllMapped(RegExp(r'[\\`*_\[\]<>~|]'), (match) => '\\${match[0]}')
    .replaceFirstMapped(
      RegExp(r'^(\d+)([.)] )'),
      (match) => '${match[1]}\\${match[2]}',
    )
    .replaceFirstMapped(RegExp(r'^([#+-])'), (match) => '\\${match[1]}');

/// A name that every system, and other notes apps, accept for a file.
String safeFileName(String title) {
  final name = title
      .replaceAll(RegExp(r'[\\/:*?"<>|#^\[\]%\x00-\x1f\x7f]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ');
  final short = String.fromCharCodes(name.runes.take(80))
      // Windows drops dots and spaces at the end.
      .replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
  // Names of devices on Windows.
  final isTaken = RegExp(
    r'^(con|prn|aux|nul|com\d|lpt\d)(\..*)?$',
    caseSensitive: false,
  ).hasMatch(short);
  return isTaken ? 'Note $short' : (short.isEmpty ? untitled : short);
}

/// Writes [files] into a new folder in [parent] and returns it. Nothing that
/// is there already is touched.
Future<Directory> writeToNewFolder(
  Directory parent,
  String name,
  List<TextFile> files,
) async {
  var folder = Directory(p.join(parent.path, name));
  for (
    var number = 2;
    await FileSystemEntity.type(folder.path) != FileSystemEntityType.notFound;
    number++
  ) {
    folder = Directory(p.join(parent.path, '$name $number'));
  }
  await folder.create();
  for (final file in files) {
    await File(p.join(folder.path, file.name)).writeAsString(file.text);
  }
  return folder;
}

/// [files] in one ZIP archive, for systems where an app cannot write to a
/// folder of the user's. Not compressed, because notes are small.
Uint8List zipOf(List<TextFile> files) {
  final (out, index) = (BytesBuilder(), BytesBuilder());
  List<int> two(int value) => [value & 0xff, value >> 8 & 0xff];
  List<int> four(int value) => [...two(value), ...two(value >> 16)];
  for (final file in files) {
    final name = utf8.encode(file.name);
    final text = utf8.encode(file.text);
    final about = [
      ...two(20), // The version of the format needed.
      ...two(0x0800), // Names are UTF-8.
      ...two(0), // Not compressed.
      ...four(0x00210000), // No time: the first day the format knows.
      ...four(_crc32(text)),
      ...four(text.length),
      ...four(text.length),
      ...two(name.length),
      ...two(0),
    ];
    index
      ..add([...four(0x02014b50), ...two(20), ...about])
      ..add([...two(0), ...two(0), ...two(0), ...four(0), ...four(out.length)])
      ..add(name);
    out
      ..add([...four(0x04034b50), ...about])
      ..add(name)
      ..add(text);
  }
  final (start, length) = (out.length, index.length);
  out
    ..add(index.takeBytes())
    ..add([
      ...four(0x06054b50),
      ...four(0),
      ...two(files.length),
      ...two(files.length),
      ...four(length),
      ...four(start),
      ...two(0),
    ]);
  return out.takeBytes();
}

final _crcTable = [
  for (var i = 0; i < 256; i++)
    Iterable<int>.generate(8)
        .fold(i, (crc, _) => crc.isOdd ? 0xedb88320 ^ (crc >> 1) : crc >> 1),
];

int _crc32(List<int> bytes) =>
    bytes.fold(
      0xffffffff,
      (crc, byte) => _crcTable[(crc ^ byte) & 0xff] ^ (crc >> 8),
    ) ^
    0xffffffff;
