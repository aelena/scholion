import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../data/book.dart';
import '../../data/book_files.dart';
import '../../data/library_database.dart';
import '../../data/library_folder.dart';
import '../../design/tokens.dart';
import '../../features/library/library_controller.dart';
import '../reader/reader_screen.dart';
import '../widgets/sheets.dart';
import '../widgets/word_button.dart';
import 'import_notice.dart';
import 'library_screen.dart';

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

/// The library screen on the user's own books.
class LibraryHome extends StatefulWidget {
  const LibraryHome({super.key, this.open = openLibrary});

  final Future<LibraryController> Function() open;

  @override
  State<LibraryHome> createState() => _LibraryHomeState();
}

class _LibraryHomeState extends State<LibraryHome> {
  LibraryController? _library;
  Object? _error;

  /// A system file dialog is open, or its files are being fetched.
  bool _isPicking = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    _library?.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    try {
      final library = await widget.open();
      if (!mounted) return library.dispose();
      setState(() => _library = library);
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
    final library = _library!;
    final session = library.read(book);
    if (session == null) return book;
    await Navigator.of(context)
        .push(fadeRoute<void>(context, (_) => ReaderScreen(session: session)));
    return library.refresh(book.id) ?? book;
  }

  @override
  Widget build(BuildContext context) {
    final library = _library;
    if (library == null) return _opening(context);
    return ListenableBuilder(
      listenable: library,
      builder: (context, _) => LibraryScreen(
        books: library.books,
        search: library.search,
        onImport: _import,
        onSave: library.save,
        onRead: _read,
        notice: switch (library.import) {
          null => null,
          final report => ImportNotice(
            report: report,
            onStop: library.stopImport,
            onDismiss: library.dismissImport,
          ),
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
