import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'book.dart';
import 'formats/book_inspection.dart';

/// A book file copied into the app's folder, not yet part of the library.
class StagedBook {
  const StagedBook({
    required this.path,
    required this.sha256,
    required this.format,
    required this.metadata,
  });

  final String path;
  final String sha256;
  final BookFormat format;
  final BookMetadata metadata;

  String get id => bookIdOf(sha256);
}

/// `bk_` and the first 26 characters of the hash in lowercase base32.
String bookIdOf(String sha256) {
  const letters = 'abcdefghijklmnopqrstuvwxyz234567';
  final bits = BigInt.parse(sha256, radix: 16);
  return [
    'bk_',
    for (var i = 1; i <= 26; i++)
      letters[((bits >> (256 - 5 * i)) & BigInt.from(31)).toInt()],
  ].join();
}

/// The app's own copies of book files. The originals are only ever read.
///
/// Everything slow happens on another isolate, so the interface never waits.
class BookFiles {
  const BookFiles(this.folder);

  final Directory folder;

  Directory get _staging => Directory(p.join(folder.path, 'incoming'));

  /// Checks the book at [source] and copies it in. Throws a [BookException]
  /// when it cannot join the library.
  Future<StagedBook> stage(String source) {
    final staging = _staging.path;
    return Isolate.run(() => _stage(source, staging));
  }

  /// Moves a staged copy to its place, and returns that place relative to the
  /// library folder. The folder itself can move: iPadOS renames it on updates.
  String keep(StagedBook book) {
    final path = 'books/${book.id}/file.${book.format.name}';
    final file = File(p.join(folder.path, path));
    file.parent.createSync(recursive: true);
    File(book.path).renameSync(file.path);
    return path;
  }

  /// Takes the file at [localPath] out of the library. The answer puts it back,
  /// or deletes it for good.
  ///
  /// Throws a [FileSystemException] when another program holds the file.
  RemovedFile remove(String localPath) {
    final file = fileAt(localPath);
    if (!file.existsSync()) return const RemovedFile._(null, null);
    _staging.createSync(recursive: true);
    final name = '${DateTime.now().microsecondsSinceEpoch}-$pid.removed';
    return RemovedFile._(
      file.renameSync(p.join(_staging.path, name)),
      file.path,
    );
  }

  /// The file at [localPath], as [keep] returned it.
  File fileAt(String localPath) => File(p.join(folder.path, localPath));

  void discard(StagedBook book) => File(book.path).deleteSync();

  bool holds(StagedBook book) =>
      File(p.join(folder.path, 'books/${book.id}/file.${book.format.name}'))
          .existsSync();

  /// Removes copies left behind when the app was closed during an import. Only
  /// old ones, because a second window may be importing now.
  Future<void> clearLeftovers() async {
    if (!_staging.existsSync()) return;
    final cutoff = DateTime.now().subtract(const Duration(days: 1));
    await for (final file in _staging.list()) {
      if ((await file.stat()).modified.isBefore(cutoff)) await file.delete();
    }
  }

  /// Every file under [path] that looks like a book, by name.
  static Future<List<String>> findIn(String path) =>
      Isolate.run(() => _findIn(path));
}

/// A book file that waits to be deleted, where the next start would clean it up
/// if the app stopped now.
class RemovedFile {
  const RemovedFile._(this._file, this._home);

  final File? _file;
  final String? _home;

  void putBack() => _file?.renameSync(_home!);

  void delete() {
    try {
      _file?.deleteSync();
      // Its folder is named after the book, and holds nothing else.
      if (_home case final home?) File(home).parent.deleteSync();
    } on FileSystemException {
      // Tidied up at the next start.
    }
  }
}

const _extensions = {'.pdf', '.epub', '.mobi', '.azw3', '.azw'};

/// Whether the file at [path] is called like a book.
bool hasBookName(String path) =>
    _extensions.contains(p.extension(path).toLowerCase());

Future<List<String>> _findIn(String path) async {
  final found = <String>[];
  final pending = [Directory(path)];
  while (pending.isNotEmpty) {
    try {
      await for (final entry in pending.removeLast().list(followLinks: false)) {
        // Hidden files include the `._book.pdf` stubs that macOS leaves on
        // shared drives.
        if (p.basename(entry.path).startsWith('.')) continue;
        if (entry is Directory) pending.add(entry);
        if (entry is File && hasBookName(entry.path)) found.add(entry.path);
      }
    } on FileSystemException {
      // A folder this user may not read. The others still count.
    }
  }
  return found..sort();
}

StagedBook _stage(String source, String staging) {
  final RandomAccessFile input;
  try {
    input = File(source).openSync();
  } on FileSystemException {
    throw const BookException(BookProblem.unreadable);
  }
  try {
    final (format, metadata) = _inspect(input);
    final (path, hash) = _copy(input, staging);
    return StagedBook(
      path: path,
      sha256: hash,
      format: format,
      metadata: metadata,
    );
  } finally {
    input.closeSync();
  }
}

(BookFormat, BookMetadata) _inspect(RandomAccessFile input) {
  try {
    return inspectBook(input);
  } on BookException {
    rethrow;
  } on FileSystemException {
    throw const BookException(BookProblem.unreadable);
  } catch (_) {
    // Books are untrusted input, so whatever a broken one triggers in a parser
    // must not stop the import.
    throw const BookException(BookProblem.damaged);
  }
}

(String path, String hash) _copy(RandomAccessFile input, String staging) {
  Directory(staging).createSync(recursive: true);
  // Unique, because a second window may be importing too.
  final name = '${DateTime.now().microsecondsSinceEpoch}-$pid.part';
  final copy = File(p.join(staging, name));
  final output = copy.openSync(mode: FileMode.writeOnly);
  try {
    final digest = _DigestSink();
    final hash = sha256.startChunkedConversion(digest);
    input.setPositionSync(0);
    while (true) {
      final List<int> chunk;
      try {
        chunk = input.readSync(1 << 20);
      } on FileSystemException {
        throw const BookException(BookProblem.unreadable);
      }
      if (chunk.isEmpty) break;
      hash.add(chunk);
      output.writeFromSync(chunk);
    }
    hash.close();
    output
      ..flushSync()
      ..closeSync();
    return (copy.path, '${digest.value}');
  } catch (error) {
    try {
      output.closeSync();
    } on FileSystemException {
      // Already closed.
    }
    copy.deleteSync();
    // The only thing written here is the copy.
    throw error is FileSystemException
        ? const BookException(BookProblem.notSaved)
        : error;
  }
}

class _DigestSink implements Sink<Digest> {
  late final Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
