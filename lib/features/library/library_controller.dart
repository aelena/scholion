import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../data/annotation_repository.dart';
import '../../data/book.dart';
import '../../data/book_files.dart';
import '../../data/book_repository.dart';
import '../../data/formats/book_inspection.dart';
import '../../data/ink.dart';
import '../../data/library_database.dart';
import '../../data/zettel_repository.dart';
import '../annotations/annotations_controller.dart';
import '../export/json_export.dart';
import '../export/markdown_export.dart';
import '../export/pdf_export.dart';
import '../reading/reading_session.dart';
import '../zettels/notes_controller.dart';
import 'sort_key.dart';

/// A file that could not be added, and why.
typedef ImportFailure = ({String name, BookProblem problem});

/// How an import is going, or how it went.
class ImportReport {
  const ImportReport({
    required this.total,
    this.added = 0,
    this.alreadyHere = 0,
    this.failures = const [],
    this.isRunning = true,
  });

  final int total;
  final int added;
  final int alreadyHere;
  final List<ImportFailure> failures;
  final bool isRunning;

  int get done => added + alreadyHere + failures.length;

  ImportReport _with({
    int added = 0,
    int alreadyHere = 0,
    ImportFailure? failure,
    bool? isRunning,
  }) => ImportReport(
    total: total,
    added: this.added + added,
    alreadyHere: this.alreadyHere + alreadyHere,
    failures: [...failures, ?failure],
    isRunning: isRunning ?? this.isRunning,
  );
}

/// The user's books, and everything the library screen can do with them.
class LibraryController extends ChangeNotifier {
  LibraryController(this._database, this._files)
    : _repository = BookRepository(_database),
      notes = NotesController(ZettelRepository(_database)) {
    final books = [
      for (final book in _repository.all()) (sortKey(book.title), book),
    ]..sort((a, b) => _compare(a, b));
    _sorted = books;
    _publish();
  }

  final LibraryDatabase _database;
  final BookRepository _repository;
  final BookFiles _files;

  /// The user's own notes.
  final NotesController notes;

  /// Of the book that was opened last.
  AnnotationsController? _annotations;

  late final List<(String, Book)> _sorted;
  late List<Book> _books;
  ImportReport? _import;
  bool _isStopping = false;
  bool _isDisposed = false;

  /// By title. A new list whenever anything in it changed.
  List<Book> get books => _books;

  /// The running import, or the last one until it is dismissed.
  ImportReport? get import => _import;

  /// The books that match [query], or null when it asks for nothing.
  Set<String>? search(String query) => _repository.search(query);

  void save(Book book) {
    _repository.saveDetails(book);
    _put(book);
    notifyListeners();
  }

  /// Opens [book] for reading, where the user left it. Null when its file is
  /// not on this device. [annotationId] is a highlight to open it at, or
  /// else [page] in a PDF or [words] in an e-book. Call [refresh] once the reader is closed.
  ReadingSession? read(
    Book book, {
    String? annotationId,
    int? page,
    String? words,
  }) {
    final path = _repository.localPath(book.id);
    if (path == null) return null;
    final openedAt = DateTime.now();
    final annotations = AnnotationsController(
      AnnotationRepository(_database),
      book.id,
      onCited: notes.refresh,
    );
    _annotations?.close();
    _annotations = annotations;
    return ReadingSession(
      book: book,
      file: _files.fileAt(path),
      annotations: annotations,
      notes: notes,
      annotationId: annotationId,
      page: page,
      words: words,
      pen: Pen.parse(_database.setting('pen')),
      onPen: (pen) {
        if (!_isDisposed) _database.keepSetting('pen', pen.toJson());
      },
      start: _repository.position(book.id),
      text: _repository.text,
      onText: (text) {
        if (!_isDisposed) _repository.saveText(text);
      },
      onMoved: (position) {
        // The window can close while a book is open.
        if (_isDisposed) return;
        _repository.savePosition(book.id, position, openedAt: openedAt);
      },
    );
  }

  /// Shows what reading changed about a book, such as its current page, and
  /// returns the book as it is now.
  Book? refresh(String id) {
    if (_isDisposed) return null;
    // They show what was written on the highlights they cite.
    notes.refresh();
    final book = _repository.byId(id);
    if (book == null) return null;
    _put(book);
    notifyListeners();
    return book;
  }

  /// Deletes only the file of [book]. Throws when that failed, and then nothing
  /// has changed.
  void removeFile(Book book) => _withoutFile(
    book,
    () => _repository.clearLocalFile(book.id),
    after: () => _put(_repository.byId(book.id)!),
  );

  /// Deletes [book] with everything marked in it. Throws when that failed, and
  /// then nothing has changed.
  void delete(Book book) => _withoutFile(
    book,
    () => _repository.delete(book.id),
    after: () {
      _sorted.removeWhere((entry) => entry.$2.id == book.id);
      _publish();
      notes.refresh();
    },
  );

  void _withoutFile(
    Book book,
    void Function() write, {
    required void Function() after,
  }) {
    final path = _repository.localPath(book.id);
    final removed = path == null ? null : _files.remove(path);
    try {
      write();
    } catch (_) {
      removed?.putBack();
      rethrow;
    }
    removed?.delete();
    after();
    notifyListeners();
  }

  /// Writes a copy of the PDF of [book] to [target], with everything marked in
  /// it, and returns how many marks could not be placed.
  Future<int> exportPdfOf(
    Book book,
    File target, {
    required ExportColors colors,
    required Future<String?> Function() askPassword,
  }) => exportPdf(
    source: _files.fileAt(_repository.localPath(book.id)!),
    target: target,
    marks: AnnotationRepository(_database).ofBook(book.id),
    colors: colors,
    askPassword: askPassword,
  );

  /// Everything marked in [book], as Markdown.
  String markdownOf(Book book) => notesAsMarkdown(
    book,
    AnnotationRepository(_database).ofBook(book.id),
    citing: _citing(book),
    titleOf: (id) => notes.entry(id)?.title,
  );

  /// The same for other programs, with all details.
  String jsonOf(Book book) => notesAsJson(
    book,
    AnnotationRepository(_database).ofBook(book.id),
    citing: _citing(book),
    now: DateTime.now(),
  );

  List<CitingNote> _citing(Book book) {
    final cites = <String, List<String>>{};
    for (final MapEntry(key: mark, value: citing)
        in notes.citing(book.id).entries) {
      for (final (:id, title: _) in citing) {
        (cites[id] ??= []).add(mark);
      }
    }
    return [
      for (final MapEntry(key: id, value: marks) in cites.entries)
        if (notes.byId(id) case final note?) (note: note, cites: marks),
    ]..sort((a, b) => a.note.id.compareTo(b.note.id));
  }

  Future<void> importFolder(String path) async =>
      importFiles(await BookFiles.findIn(path));

  /// Adds the books at [paths] one after another. One that fails is reported
  /// and does not stop the rest.
  Future<void> importFiles(List<String> paths) async {
    if (_import?.isRunning ?? false) return;
    _isStopping = false;
    var report = ImportReport(total: paths.length);
    _import = report;
    notifyListeners();
    for (final path in paths) {
      if (_isStopping || _isDisposed) break;
      BookProblem? problem;
      try {
        final staged = await _files.stage(path);
        if (_isDisposed) {
          _files.discard(staged);
          return;
        }
        report = _keep(staged, path)
            ? report._with(added: 1)
            : report._with(alreadyHere: 1);
      } on BookException catch (error) {
        problem = error.problem;
      } on Exception {
        // The database or the disk refused. Nothing was half-saved.
        problem = BookProblem.notSaved;
      }
      if (problem != null) {
        report = report._with(
          failure: (name: p.basename(path), problem: problem),
        );
      }
      if (_isDisposed) return;
      _import = report;
      notifyListeners();
      // Every other file would fail in the same way.
      if (problem == BookProblem.notSaved) break;
    }
    if (_isDisposed) return;
    _import = report._with(isRunning: false);
    notifyListeners();
  }

  /// Adds the file at [path] if it is the book [id], and returns why not when it
  /// is not added.
  Future<BookProblem?> addLinked(String id, String path) async {
    try {
      final staged = await _files.stage(path);
      if (_isDisposed || staged.id != id) {
        _files.discard(staged);
        return BookProblem.anotherBook;
      }
      _keep(staged, path);
      notifyListeners();
      return null;
    } on BookException catch (error) {
      return error.problem;
    } on Exception {
      return BookProblem.notSaved;
    }
  }

  /// Tells the user that the system could not hand over the chosen files.
  void reportFailedChoice() {
    _import = const ImportReport(
      total: 1,
      failures: [(name: 'What you chose', problem: BookProblem.unreadable)],
      isRunning: false,
    );
    notifyListeners();
  }

  /// Ends the import after the file it is working on.
  void stopImport() => _isStopping = true;

  void dismissImport() {
    if (_import?.isRunning ?? true) return;
    _import = null;
    notifyListeners();
  }

  /// Returns whether the library gained something.
  bool _keep(StagedBook staged, String source) {
    final known = _repository.byId(staged.id);
    if (known != null && known.isOnDevice && _files.holds(staged)) {
      _files.discard(staged);
      return false;
    }
    final localPath = _files.keep(staged);
    if (known != null) {
      // Known from sync, or its file went missing.
      _repository.setLocalFile(
        staged.id,
        localPath: localPath,
        pageCount: staged.metadata.pageCount,
      );
      _put(_repository.byId(staged.id)!);
      return true;
    }
    final metadata = staged.metadata;
    final book = Book(
      id: staged.id,
      title: metadata.title ?? titleFromFileName(source),
      authors: metadata.authors,
      year: metadata.year,
      series: metadata.series,
      format: staged.format,
      pageCount: metadata.pageCount,
    );
    _repository.add(book, sha256: staged.sha256, localPath: localPath);
    _put(book);
    return true;
  }

  void _put(Book book) {
    _sorted.removeWhere((entry) => entry.$2.id == book.id);
    final entry = (sortKey(book.title), book);
    var (low, high) = (0, _sorted.length);
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (_compare(_sorted[middle], entry) < 0) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    _sorted.insert(low, entry);
    _publish();
  }

  void _publish() =>
      _books = List.unmodifiable([for (final (_, book) in _sorted) book]);

  static int _compare((String, Book) a, (String, Book) b) {
    final byTitle = a.$1.compareTo(b.$1);
    return byTitle != 0 ? byTitle : a.$2.id.compareTo(b.$2.id);
  }

  @override
  void dispose() {
    _isDisposed = true;
    _annotations?.close();
    notes.close();
    _database.close();
    super.dispose();
  }
}

/// `The_Essays.pdf` becomes `The Essays`.
String titleFromFileName(String path) {
  final name = p.basenameWithoutExtension(path).replaceAll('_', ' ').trim();
  return name.isEmpty ? p.basename(path) : name;
}
