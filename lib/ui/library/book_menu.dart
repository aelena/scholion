import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../data/book.dart';
import '../../design/tokens.dart';
import '../../features/export/pdf_export.dart';
import '../../features/library/library_words.dart';
import '../widgets/sheets.dart';
import '../widgets/word_button.dart';

/// What the rare actions of a book do. Each may throw when it failed.
class BookActions {
  const BookActions({
    required this.chooseProjects,
    required this.exportPdf,
    required this.exportMarkdown,
    required this.exportJson,
    required this.removeFile,
    required this.delete,
  });

  /// Called once the menu is closed.
  final VoidCallback chooseProjects;

  /// Returns how many marks could not be placed, or null when the user did not
  /// save the copy.
  final Future<int?> Function() exportPdf;

  /// Both return whether the user saved it.
  final Future<bool> Function() exportMarkdown;
  final Future<bool> Function() exportJson;
  final VoidCallback removeFile;
  final VoidCallback delete;
}

/// The actions that are not needed often: projects, exporting and deleting.
Future<void> showBookMenu(
  BuildContext context, {
  required Book book,
  required BookActions actions,
}) => showWordDialog(
  context,
  label: 'More',
  builder: (_) => _BookMenu(book: book, actions: actions),
);

enum _Step { choosing, working, removing, deleting, told }

class _BookMenu extends StatefulWidget {
  const _BookMenu({required this.book, required this.actions});

  final Book book;
  final BookActions actions;

  @override
  State<_BookMenu> createState() => _BookMenuState();
}

class _BookMenuState extends State<_BookMenu> {
  var _step = _Step.choosing;
  var _message = '';

  Book get _book => widget.book;

  void _tell(String message) => setState(() {
    _step = _Step.told;
    _message = message;
  });

  /// [export] returns what to say, or null when the user changed their mind.
  Future<void> _export(Future<String?> Function() export) async {
    setState(() => _step = _Step.working);
    String? message;
    try {
      message = await export();
    } on ExportCancelled {
      message = null;
    } on Exception {
      message =
          'The copy could not be made. The device may be full, or the file '
          'you chose is open in another program.';
    }
    if (!mounted) return;
    if (message == null) {
      setState(() => _step = _Step.choosing);
    } else {
      _tell(message);
    }
  }

  void _exportPdf() => _export(() async {
    final leftOut = await widget.actions.exportPdf();
    return switch (leftOut) {
      null => null,
      0 => 'Saved. The book itself has not changed.',
      _ =>
        'Saved, without ${countOf(leftOut, 'mark')} that could not be placed. '
            'The book itself has not changed.',
    };
  });

  void _exportNotes(Future<bool> Function() export) =>
      _export(() async => await export() ? 'Saved.' : null);

  void _run(VoidCallback action) {
    try {
      action();
    } on FileSystemException {
      return _tell(
        'Nothing was deleted, because the file is still in use. Close it in '
        'other programs and try again.',
      );
    } on Exception {
      return _tell('Nothing was deleted. The device may be full.');
    }
    Navigator.of(context).pop();
  }

  String get _removeWarning => _book.isUploaded
      ? 'The file is deleted from this device and can be downloaded again. '
            'Your highlights, notes and pen notes stay.'
      : 'This is the only copy in the library. To read the book again you '
            'would have to import the same file. Your highlights, notes and '
            'pen notes stay.';

  String get _deleteWarning {
    final marks = switch (_book.markCount) {
      0 => 'Nothing is marked in it.',
      1 => 'The one thing you marked in it is deleted too. Linked notes stay.',
      final count =>
        'All $count things you marked in it are deleted too. Linked notes '
            'stay.',
    };
    return 'The book is deleted from every device. $marks This cannot be '
        'undone.';
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return PopScope(
      // The copy would go on being made out of sight.
      canPop: _step != _Step.working,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                _book.title,
                style: AppType.bodyItalic.copyWith(color: colors.inkSoft),
              ),
            ),
            const SizedBox(height: Space.l),
            ...switch (_step) {
              _Step.choosing => _choices(colors),
              _Step.working => [_line('Making the copy…', colors)],
              _Step.removing => _confirm(
                colors,
                _removeWarning,
                'remove',
                () => _run(widget.actions.removeFile),
              ),
              _Step.deleting => _confirm(
                colors,
                _deleteWarning,
                'delete everywhere',
                () => _run(widget.actions.delete),
              ),
              _Step.told => [
                _line(_message, colors),
                const SizedBox(height: Space.l),
                _close(),
              ],
            },
          ],
        ),
      ),
    );
  }

  Widget _line(String text, AppColors colors) => Semantics(
    liveRegion: true,
    child: Text(text, style: AppType.body.copyWith(color: colors.ink)),
  );

  Widget _close() => WordButton(
    'close',
    onPressed: Navigator.of(context).pop,
    minHeight: Targets.action,
  );

  List<Widget> _confirm(
    AppColors colors,
    String warning,
    String action,
    VoidCallback onPressed,
  ) => [
    _line(warning, colors),
    const SizedBox(height: Space.l),
    Wrap(
      spacing: LibraryMetrics.actionGap,
      children: [
        WordButton(
          action,
          onPressed: onPressed,
          minHeight: Targets.action,
          color: colors.accent,
        ),
        WordButton(
          'keep it',
          onPressed: () => setState(() => _step = _Step.choosing),
          minHeight: Targets.action,
          isUnderlined: true,
        ),
      ],
    ),
  ];

  List<Widget> _choices(AppColors colors) => [
    for (final (word, hint, onPressed) in [
      (
        'projects',
        'Put the book into a project, or take it out.',
        () {
          Navigator.of(context).pop();
          widget.actions.chooseProjects();
        },
      ),
      if (_book.markCount > 0) ...[
        if (_book.canRead && _book.format == BookFormat.pdf)
          (
            'export pdf',
            'A copy with your highlights, notes and pen notes in it.',
            _exportPdf,
          ),
        (
          'export markdown',
          'Highlights and notes to read, or for a notes app.',
          () => _exportNotes(widget.actions.exportMarkdown),
        ),
        (
          'export json',
          'The same with all details, for other programs.',
          () => _exportNotes(widget.actions.exportJson),
        ),
      ],
      if (_book.isOnDevice)
        (
          'remove from this device',
          'Deletes only the file. What you marked stays.',
          () => setState(() => _step = _Step.removing),
        ),
      (
        'delete everywhere',
        'Deletes the book and everything you marked in it.',
        () => setState(() => _step = _Step.deleting),
      ),
    ]) ...[
      WordButton(word, onPressed: onPressed, minHeight: Targets.action),
      Text(hint, style: AppType.hint.copyWith(color: colors.inkFaint)),
      const SizedBox(height: Space.m),
    ],
    const SizedBox(height: Space.s),
    _close(),
  ];
}
