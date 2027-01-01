import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../data/annotation.dart';
import '../../data/book.dart';
import '../../data/book_files.dart';
import '../../data/deep_link.dart';
import '../../data/ink.dart';
import '../../data/library_database.dart';
import '../../data/library_folder.dart';
import '../../data/zettel_repository.dart';
import '../../design/tokens.dart';
import '../../features/export/linked_notes_export.dart';
import '../../features/export/markdown_export.dart';
import '../../features/library/library_controller.dart';
import '../../features/library/library_words.dart';
import '../notes/notes_screen.dart';
import '../reader/ask_dialog.dart';
import '../reader/reader_screen.dart';
import '../widgets/sheets.dart';
import '../widgets/word_button.dart';
import 'book_menu.dart';
import 'import_notice.dart';
import 'library_screen.dart';
import 'project_chooser.dart';

/// Opens the library kept on this device.
Future<LibraryController> openLibrary() async {
  final folder = await libraryFolder();
  final database = await LibraryDatabase.open(
    p.join(folder.path, 'library.db'),
  );
  final files = BookFiles(folder);
  // Tidying up must neither delay nor prevent opening the library.
  unawaited(files.clearLeftovers().catchError((_) {}));
  return LibraryController(database, files);
}

/// Asks for a place and writes the notes there: into a new folder where an app
/// may do that, or else as one ZIP file. Returns where they are, or null when
/// the user changed their mind.
Future<String?> saveNotesWithDialog(List<TextFile> files) async {
  final name = 'Scholion notes ${dayOf(DateTime.now())}';
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    final parent = await FilePicker.pickDirectory();
    if (parent == null) return null;
    final folder = await writeToNewFolder(
      Directory(parent.toFilePath()),
      name,
      files,
    );
    return folder.path;
  }
  final place = await FilePicker.saveFile(
    fileName: '$name.zip',
    mimeType: 'application/zip',
    bytes: zipOf(files),
  );
  return place == null ? null : '$name.zip';
}

/// The links that opened the app, and those pressed while it runs.
Stream<Uri> systemLinks() => AppLinks().uriLinkStream;

/// Asks with the system's own dialog where to keep [file].
Future<bool> saveWithDialog(File file, String name, String type) async {
  final options = WindowsOptions(
    saveExtensions: [p.extension(name).substring(1)],
  );
  final place = FilePicker.supportsSaveFileFromStream
      ? await FilePicker.saveFileFromStream(
          fileName: name,
          mimeType: type,
          data: file.openRead().map(Uint8List.fromList),
        )
      : await FilePicker.saveFile(
          fileName: name,
          mimeType: type,
          bytes: await file.readAsBytes(),
          windowsOptions: options,
        );
  return place != null;
}

/// The library screen on the user's own books.
class LibraryHome extends StatefulWidget {
  const LibraryHome({
    super.key,
    this.open = openLibrary,
    this.saveNotes = saveNotesWithDialog,
    this.links = systemLinks,
    this.saveCopy = saveWithDialog,
  });

  final Future<LibraryController> Function() open;
  final Future<String?> Function(List<TextFile> files) saveNotes;
  final Stream<Uri> Function() links;

  /// Asks where to keep the file that is given, under the name suggested.
  /// Returns whether it was kept.
  final Future<bool> Function(File file, String name, String type) saveCopy;

  @override
  State<LibraryHome> createState() => _LibraryHomeState();
}

class _LibraryHomeState extends State<LibraryHome> {
  LibraryController? _library;
  Object? _error;

  /// A system file dialog is open, or its files are being fetched.
  bool _isPicking = false;
  StreamSubscription<Uri>? _links;

  /// A link that came before the library was open.
  DeepLink? _waiting;

  /// A link that led to a book that is not here.
  LostLink? _lost;

  @override
  void initState() {
    super.initState();
    _links = widget.links().listen(
      (address) {
        final link = DeepLink.tryParse(address);
        if (link != null) _follow(link);
      },
      // Such as a system without them.
      onError: (_) {},
    );
    _open();
  }

  @override
  void dispose() {
    _links?.cancel();
    _library?.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    try {
      final library = await widget.open();
      if (!mounted) return library.dispose();
      setState(() => _library = library);
      if (_waiting case final link?) _follow(link);
    } on Exception catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  static bool get _hasFolders =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  Future<void> _import() async {
    final library = _library!;
    if (_isPicking || (library.import?.isRunning ?? false)) return;
    // Android and iPadOS hand over files one by one, never a folder's path.
    final source = _hasFolders
        ? await askImportSource(context)
        : ImportSource.files;
    if (source == null || !mounted) return;
    _isPicking = true;
    try {
      switch (source) {
        case ImportSource.folder:
          final folder = await FilePicker.pickDirectory();
          if (folder != null && mounted) {
            await library.importFolder(folder.toFilePath());
          }
        case ImportSource.files:
          final files = await FilePicker.pickFiles(
            // The phone systems do not know every book format by name, so they
            // offer all files. The import looks inside each one anyway.
            type: _hasFolders ? FileType.custom : FileType.any,
            allowedExtensions: _hasFolders
                ? const ['pdf', 'epub', 'mobi', 'azw3', 'azw']
                : null,
          );
          if (files.isEmpty || !mounted) return;
          await library.importFiles([for (final file in files) ?file.path]);
          // There the system hands over copies, which would fill the device.
          if (!_hasFolders) await FilePicker.clearTemporaryFiles();
      }
    } on PlatformException {
      // Such as a full device, on systems that copy the files first.
      if (mounted) library.reportFailedChoice();
    } finally {
      _isPicking = false;
    }
  }

  Future<Book> _read(Book book) async {
    await _openBook(book);
    return _library!.refresh(book.id) ?? book;
  }

  /// Opens [book], and then any other book that a note led to from there.
  /// False at once when it cannot be opened, or else true once it is closed.
  Future<bool> _openBook(
    Book book, {
    String? annotationId,
    int? page,
    String? words,
    String? noteId,
    String backWord = 'library',
  }) async {
    final library = _library!;
    final session = library.read(
      book,
      annotationId: annotationId,
      page: page,
      words: words,
    );
    if (session == null) return false;
    final next = await Navigator.of(context).push(
      fadeRoute<PassageInBook>(
        context,
        (_) => ReaderScreen(
          session: session,
          noteId: noteId,
          backWord: backWord,
          onOpenNote: _openNoteFromBook,
          canOpen: (passage) => _bookOf(passage) != null,
        ),
      ),
    );
    library.refresh(book.id);
    if (next != null && mounted) {
      await _openPassage(next.passage, next.noteId, backWord: backWord);
    }
    return true;
  }

  /// Opens the book a link leads to, in place of whatever is open.
  Future<void> _follow(DeepLink link) async {
    final library = _library;
    if (library == null) {
      _waiting = link;
      return;
    }
    _waiting = null;
    final book = library.books
        .where((book) => book.id == link.bookId && book.canRead)
        .firstOrNull;
    Navigator.of(context).popUntil((route) => route.isFirst);
    final lost = book == null ? LostLink(link) : null;
    setState(() => _lost = lost);
    if (book == null) {
      final file = link.file;
      if (file == null || !await FileSystemEntity.isFile(file)) return;
      if (mounted && _lost == lost) {
        setState(() => _lost = LostLink(link, file: file));
      }
      return;
    }
    // What was open keeps its text first.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await _openBook(
      book,
      annotationId: link.annotationId,
      page: link.page,
      words: link.words,
    );
  }

  /// Adds the book that a link leads to, and opens it unless the user has gone
  /// on to something else.
  Future<void> _addLost() async {
    final LostLink(:link, :file) = _lost!;
    final adding = LostLink(link, file: file, isAdding: true);
    setState(() => _lost = adding);
    final problem = await _library!.addLinked(link.bookId, file!);
    if (!mounted || _lost != adding) return;
    setState(
      () => _lost = problem == null
          ? null
          : LostLink(link, file: file, problem: problem),
    );
    if (problem == null && ModalRoute.of(context)!.isCurrent) {
      await _follow(link);
    }
  }

  Future<String?> _exportNotes() async {
    if (_isPicking) return null;
    _isPicking = true;
    try {
      final files = _library!.notes.asFiles();
      final place = await widget.saveNotes(files);
      return place == null
          ? null
          : '${countOf(files.length, 'note')} exported to $place';
    } on Exception {
      return 'The notes could not be exported. Try another folder.';
    } finally {
      _isPicking = false;
    }
  }

  Future<bool> _openPassage(
    CitedPassage passage,
    String noteId, {
    String backWord = 'back to note',
  }) async {
    final book = _bookOf(passage);
    return book != null &&
        await _openBook(
          book,
          annotationId: passage.annotationId,
          noteId: noteId,
          backWord: backWord,
        );
  }

  /// Null when it cannot be read on this device.
  Book? _bookOf(CitedPassage passage) => _library!.books
      .where((book) => book.id == passage.bookId && book.canRead)
      .firstOrNull;

  Book? _bookWith(String id) =>
      _library!.books.where((book) => book.id == id).firstOrNull;

  Future<void> _chooseBooks(String projectId) => chooseBooksOf(
    context,
    _library!.notes,
    projectId: projectId,
    books: _library!.books,
  );

  Future<void> _openNotes(String query, {String? openId}) =>
      Navigator.of(context).push(
        fadeRoute<void>(
          context,
          (_) => NotesScreen(
            notes: _library!.notes,
            query: query,
            openId: openId,
            bookWith: _bookWith,
            onOpenBook: (book, noteId) => _openBook(
              book,
              noteId: noteId,
              backWord: noteId == null ? 'back to notes' : 'back to note',
            ),
            onChooseBooks: _chooseBooks,
            onExport: _exportNotes,
            onOpenPassage: _openPassage,
            onOpenAddress: openInBrowser,
          ),
        ),
      );

  /// A note over an open book. Returns the passage the user went to from there.
  Future<PassageInBook?> _openNoteFromBook(String id) {
    final navigator = Navigator.of(context);
    return navigator.push(
      fadeRoute(
        context,
        (_) => NotesScreen(
          notes: _library!.notes,
          openId: id,
          backWord: 'book',
          bookWith: _bookWith,
          onOpenPassage: (passage, noteId) async {
            if (_bookOf(passage) == null) return false;
            navigator.pop((passage: passage, noteId: noteId));
            return true;
          },
          onOpenAddress: openInBrowser,
        ),
      ),
    );
  }

  /// Makes a file with [write] and asks where to keep it.
  Future<T?> _keepCopy<T extends Object>(
    String name,
    String type,
    Future<T> Function(File file) write,
  ) async {
    final folder = await Directory.systemTemp.createTemp('scholion-export');
    try {
      final file = File(p.join(folder.path, 'copy'));
      final result = await write(file);
      return await widget.saveCopy(file, name, type) ? result : null;
    } finally {
      try {
        await folder.delete(recursive: true);
      } on FileSystemException {
        // The system clears this place on its own.
      }
    }
  }

  Future<Book?> _more(Book book) async {
    final library = _library!;
    var tries = 0;
    var isDeleted = false;
    var asksProjects = false;
    // On paper the light colours are the right ones, in either theme.
    const paper = AppColors.light;
    final colors = (
      marks: {
        for (final color in HighlightColor.values) color: paper.marks.of(color),
      },
      pens: {for (final color in PenColor.values) color: paper.pens.of(color)},
    );
    Future<bool> exportText(
      String extension,
      String type,
      String Function(Book book) text,
    ) async =>
        await _keepCopy(
          fileNameOf(book, extension, suffix: ' (notes)'),
          type,
          (file) => file.writeAsString(text(book)),
        ) !=
        null;
    await showBookMenu(
      context,
      book: book,
      actions: BookActions(
        chooseProjects: () => asksProjects = true,
        exportPdf: () => _keepCopy(
          fileNameOf(book, 'pdf', suffix: ' (annotated)'),
          'application/pdf',
          (file) => library.exportPdfOf(
            book,
            file,
            colors: colors,
            askPassword: () async =>
                mounted ? askPassword(context, isRetry: tries++ > 0) : null,
          ),
        ),
        exportMarkdown: () =>
            exportText('md', 'text/markdown', library.markdownOf),
        exportJson: () =>
            exportText('json', 'application/json', library.jsonOf),
        removeFile: () => library.removeFile(book),
        delete: () {
          library.delete(book);
          isDeleted = true;
        },
      ),
    );
    if (asksProjects && mounted) {
      await chooseProjectsOf(context, library.notes, book);
    }
    return isDeleted ? null : library.refresh(book.id) ?? book;
  }

  @override
  Widget build(BuildContext context) {
    final library = _library;
    if (library == null) return _opening(context);
    return ListenableBuilder(
      listenable: Listenable.merge([library, library.notes]),
      builder: (context, _) => LibraryScreen(
        books: library.books,
        search: library.search,
        onImport: _import,
        onSave: library.save,
        onRead: _read,
        countNotes: library.notes.countOf,
        onNotes: _openNotes,
        projects: library.notes.projects,
        onNewProject: () => askNewProject(context, library.notes),
        onOpenProject: (id) => _openNotes('', openId: id),
        onChooseBooks: _chooseBooks,
        onMore: _more,
        notice: switch ((_lost, library.import)) {
          (final lost?, _) => LostNotice(
            lost: lost,
            onAdd: _addLost,
            onClose: () => setState(() => _lost = null),
          ),
          (null, final report?) => ImportNotice(
            report: report,
            onStop: library.stopImport,
            onDismiss: library.dismissImport,
          ),
          (null, null) => null,
        },
      ),
    );
  }

  /// Blank while opening, which takes a moment at most.
  Widget _opening(BuildContext context) => Scaffold(
    body: SafeArea(
      minimum: const EdgeInsets.all(Space.xl),
      child: _error == null
          ? const SizedBox.expand()
          : Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Space.m,
              children: [
                Text(
                  _error is NewerLibrary
                      ? 'This library was used by a newer version of the app. '
                            'Please update.'
                      : 'The library could not be opened. Your books are still '
                            'on this device.',
                  style: AppType.bodyItalic.copyWith(
                    color: AppColors.of(context).inkSoft,
                  ),
                ),
                WordButton(
                  'try again',
                  onPressed: () {
                    setState(() => _error = null);
                    _open();
                  },
                  minHeight: Targets.action,
                ),
              ],
            ),
    ),
  );
}
