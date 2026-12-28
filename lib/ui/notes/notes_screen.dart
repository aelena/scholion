import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/book.dart';
import '../../data/note_shelves.dart';
import '../../data/zettel_repository.dart';
import '../../design/tokens.dart';
import '../../features/library/library_words.dart';
import '../../features/zettels/notes_controller.dart';
import '../graph/graph_place.dart';
import '../graph/graph_view.dart';
import '../library/book_list.dart';
import '../widgets/line_field.dart';
import '../widgets/list_pages.dart';
import '../widgets/pressable.dart';
import '../widgets/word_button.dart';
import 'note_chooser.dart';
import 'note_page.dart';
import 'shelves_list.dart';

/// All notes, and one of them at a time.
class NotesScreen extends StatefulWidget {
  const NotesScreen({
    super.key,
    required this.notes,
    required this.onOpenPassage,
    required this.onOpenAddress,
    this.bookWith,
    this.onOpenBook,
    this.onChooseBooks,
    this.onExport,
    this.openId,
    this.query = '',
    this.backWord = 'library',
  });

  final NotesController notes;

  /// Opens the book a passage is in, for the note that cites it. False when
  /// the book is not on this device.
  final Future<bool> Function(CitedPassage passage, String noteId)
  onOpenPassage;
  final ValueChanged<Uri> onOpenAddress;

  /// The book with an id, or null when it is not known here.
  final Book? Function(String id)? bookWith;

  /// Opens a book, and with a note the note's page beside it. False when the
  /// book is not on this device.
  final Future<bool> Function(Book book, String? noteId)? onOpenBook;

  /// Asks which books the project with this id holds.
  final ValueChanged<String>? onChooseBooks;

  /// Asks where to, and writes all notes there. Returns what to tell the user,
  /// or null when they changed their mind.
  final Future<String?> Function()? onExport;

  /// The note to start with. Null for the list.
  final String? openId;

  /// What to search for at first.
  final String query;

  /// Where leaving goes.
  final String backWord;

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

/// A note that is open. A new one gets its id once something is written.
class _Open {
  _Open(this.id);

  String? id;
}

class _NotesScreenState extends State<NotesScreen> {
  late final _search = TextEditingController(text: widget.query);
  final _searchFocus = FocusNode();

  /// The notes the user went through, the current one last. Empty in the list.
  late final _path = [if (widget.openId case final id?) _Open(id)];
  String? _message;
  Timer? _rest;

  /// Whether the notes are shown as a graph while none is open.
  bool _isGraph = false;
  final _graph = GraphPlace();
  var _order = NotesOrder.latest;

  /// The page of the latest notes.
  int _page = 0;

  NotesController get _notes => widget.notes;

  @override
  void initState() {
    super.initState();
    // Books may have other titles by now.
    _notes.forgetRead();
  }

  @override
  void dispose() {
    _rest?.cancel();
    _graph.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _open(String? id) => setState(() {
    _message = null;
    // A note that is gone is no place to come back to.
    _path
      ..removeWhere((open) => open.id == null || _notes.entry(open.id!) == null)
      ..add(_Open(id));
  });

  void _back() => setState(() {
    _message = null;
    if (_path.isNotEmpty) {
      _path.removeLast();
    } else if (_graph.theme != null) {
      _graph.showAll();
    } else {
      _isGraph = false;
    }
  });

  void _showAll() => setState(() {
    _message = null;
    _path.clear();
    _isGraph = false;
  });

  void _showGraph({required bool isList}) => setState(() {
    _message = null;
    _path.clear();
    _isGraph = true;
    _graph.showList(isList);
  });

  /// Opens the theme the user names, which is made if there is none yet.
  Future<void> _newTheme() async {
    final chosen = await chooseTheme(context, _notes);
    if (chosen == null || !mounted) return;
    final id = chosen.id ?? _notes.addTheme(chosen.title)?.id;
    if (id != null) _graph.openTheme(id);
  }

  void _find() {
    _showAll();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _delete(String id) {
    if (_notes.delete(id) != null) _onDeleted();
  }

  void _onDeleted() {
    _back();
    _onRemoved();
  }

  void _onRemoved() {
    _rest?.cancel();
    _rest = Timer(Motion.undoRest, _notes.forgetDeleted);
  }

  void _undo() {
    if (_notes.removed != null) return _notes.undoRemoval();
    final id = _notes.deleted?.id;
    _notes.undoDelete();
    if (id != null && _notes.entry(id) != null) _open(id);
  }

  Future<void> _export() async {
    // What is still being written belongs to it.
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _message = null);
    final message = await widget.onExport!();
    if (message != null && mounted) setState(() => _message = message);
  }

  Future<void> _openPassage(CitedPassage passage, String noteId) async {
    _tellOpened(await widget.onOpenPassage(passage, noteId));
  }

  Future<void> _openBook(Book book, String? noteId) async =>
      _tellOpened(await widget.onOpenBook!(book, noteId));

  void _tellOpened(bool isOpen) {
    if (!mounted) return;
    // Reading may have changed what is marked in a book.
    setState(
      () => _message = isOpen
          ? null
          : 'This book cannot be opened on this device yet.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isApple = switch (Theme.of(context).platform) {
      TargetPlatform.iOS || TargetPlatform.macOS => true,
      _ => false,
    };
    SingleActivator command(LogicalKeyboardKey key) =>
        SingleActivator(key, control: !isApple, meta: isApple);
    return PopScope(
      canPop:
          _path.isEmpty && !_isGraph ||
          widget.openId != null && _path.length == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: CallbackShortcuts(
        bindings: {
          command(LogicalKeyboardKey.keyN): () => _open(null),
          command(LogicalKeyboardKey.keyF): _find,
          const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): () =>
              Navigator.of(context).maybePop(),
        },
        // Something has to have the focus for the keys to work.
        child: Focus(
          autofocus: true,
          child: Scaffold(
            body: ListenableBuilder(
              listenable: _notes,
              builder: (context, _) => LayoutBuilder(
                builder: (context, constraints) {
                  final scale = math.max(
                    1,
                    MediaQuery.textScalerOf(context)
                            .scale(AppType.body.fontSize!) /
                        AppType.body.fontSize!,
                  );
                  return _layout(context, constraints.maxWidth / scale);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _layout(BuildContext context, double width) {
    final isNarrow = width < LibraryMetrics.mediumFrom;
    final side = isNarrow
        ? Space.l
        : width >= LibraryMetrics.roomyFrom
        ? LibraryMetrics.marginRoomy
        : Space.xl;
    final open = _path.lastOrNull;
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: side,
              vertical: NoteMetrics.headerPadding,
            ),
            child: _header(context, isNarrow: isNarrow),
          ),
          Expanded(
            child: open == null
                ? Padding(
                    padding: EdgeInsets.symmetric(horizontal: side),
                    child: _isGraph
                        ? GraphView(
                            notes: _notes,
                            place: _graph,
                            onNewTheme: _newTheme,
                            onOpenNote: _open,
                            onOpenPassage: _openPassage,
                            onRemoved: _onRemoved,
                          )
                        : _list(context, isNarrow: isNarrow),
                  )
                : SingleChildScrollView(
                    key: ObjectKey(open),
                    padding: EdgeInsets.fromLTRB(
                      side,
                      isNarrow ? Space.m : NoteMetrics.top,
                      side,
                      NoteMetrics.bottom,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: NoteMetrics.columnWidth,
                        ),
                        child: NotePage(
                          notes: _notes,
                          id: open.id,
                          onOpenNote: _open,
                          onOpenPassage: (passage) =>
                              _openPassage(passage, open.id!),
                          onOpenAddress: widget.onOpenAddress,
                          passageWord: 'open in book',
                          bookWith: widget.bookWith,
                          onOpenBook: widget.onOpenBook == null
                              ? null
                              : (book) => _openBook(book, open.id!),
                          onChooseBooks: widget.onChooseBooks,
                          onDeleted: _onDeleted,
                          onCreated: (id) => open.id = id,
                          isNarrow: isNarrow,
                        ),
                      ),
                    ),
                  ),
          ),
          if (_notice(context) case final notice?)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: side),
              child: notice,
            ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, {required bool isNarrow}) {
    final colors = AppColors.of(context);
    Widget word(
      String word,
      VoidCallback onPressed, {
      bool isCurrent = false,
    }) => WordButton(
      word,
      onPressed: onPressed,
      minHeight: Targets.action,
      color: isCurrent ? colors.ink : colors.inkSoft,
      isUnderlined: isCurrent,
    );
    final field = LineField(
      controller: _search,
      focusNode: _searchFocus,
      hint: 'search notes',
      onChanged: (_) => setState(() => _page = 0),
    );
    final isGraph = _path.isEmpty && _isGraph;
    final isList = _path.isEmpty && !_isGraph;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: LibraryMetrics.headerGap,
          children: [
            Wrap(
              spacing: LibraryMetrics.actionGap,
              children: [
                word(widget.backWord, Navigator.of(context).pop),
                word('notes', _showAll, isCurrent: true),
                if (_path.length > 1) word('back', _back),
              ],
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: LibraryMetrics.actionGap,
              children: [
                if (isList && !isNarrow)
                  SizedBox(width: LibraryMetrics.searchWidth, child: field),
                if (isGraph) ...[
                  ListenableBuilder(
                    listenable: _graph,
                    builder: (context, _) => Wrap(
                      spacing: LibraryMetrics.actionGap,
                      children: [
                        word(
                          'list',
                          () => _showGraph(isList: true),
                          isCurrent: _graph.isList,
                        ),
                        word(
                          'graph',
                          () => _showGraph(isList: false),
                          isCurrent: !_graph.isList,
                        ),
                      ],
                    ),
                  ),
                  word('new theme', _newTheme),
                ] else ...[
                  if (isList) word('graph', () => _showGraph(isList: false)),
                  word('new note', () => _open(null)),
                ],
                if (widget.onExport != null && isList && _notes.all.isNotEmpty)
                  word('export', _export),
              ],
            ),
          ],
        ),
        if (isList && isNarrow) field,
      ],
    );
  }

  /// Below the header, because it is about the list alone.
  Widget _orders(BuildContext context) {
    final colors = AppColors.of(context);
    return Wrap(
      spacing: LibraryMetrics.actionGap,
      children: [
        for (final order in NotesOrder.values)
          WordButton(
            order.word,
            onPressed: () => setState(() => _order = order),
            minHeight: Targets.action,
            color: order == _order ? colors.ink : colors.inkSoft,
            isUnderlined: order == _order,
            isSelected: order == _order,
          ),
      ],
    );
  }

  Widget _list(BuildContext context, {required bool isNarrow}) {
    if (_notes.all.isEmpty || _order == NotesOrder.latest) {
      return _latest(context, isNarrow: isNarrow);
    }
    final query = _search.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.m,
      children: [
        _orders(context),
        Expanded(
          child: ShelvesList(
            key: ValueKey(_order),
            shelves: _notes.shelves,
            order: _order,
            query: query,
            found: NotesController.isAsking(query)
                ? {for (final note in _notes.search(query)) note.id}
                : null,
            onOpen: _open,
            onOpenPassage: _openPassage,
            canOpenBook: (id) => widget.bookWith?.call(id)?.canRead ?? false,
            onOpenBook: widget.onOpenBook == null
                ? null
                : (id) {
                    final book = widget.bookWith?.call(id);
                    if (book != null) _openBook(book, null);
                  },
            isNarrow: isNarrow,
          ),
        ),
        if (!NotesController.isAsking(query))
          Padding(
            padding: const EdgeInsets.only(bottom: Space.l),
            child: Text(
              _total,
              style: AppType.hint.copyWith(
                color: AppColors.of(context).inkFaint,
              ),
            ),
          ),
      ],
    );
  }

  /// What the order goes through, such as `312 notes, 14 themes`.
  String get _total {
    final shelves = _notes.shelves;
    int named(List<Shelf> all) => all.where((it) => it.name != null).length;
    final notes = countOf(shelves.noteCount, 'note');
    return switch (_order) {
      NotesOrder.latest => notes,
      NotesOrder.themes => '$notes, ${countOf(named(shelves.themes), 'theme')}',
      NotesOrder.books => '$notes, ${countOf(named(shelves.books), 'book')}',
      NotesOrder.sequences =>
        '${countOf(shelves.sequences.length, 'note')}, '
            '${countOf(shelves.sequences.where((it) => it.depth == 0).length, 'sequence')}',
    };
  }

  Widget _latest(BuildContext context, {required bool isNarrow}) {
    if (_notes.all.isEmpty) {
      return EmptyLibrary(
        sentence: 'Nothing here yet.',
        action: 'new note',
        onPressed: () => _open(null),
      );
    }
    final found = _notes.search(_search.text);
    if (found.isEmpty) {
      return EmptyLibrary(
        sentence: 'No note matches.',
        action: 'show all',
        onPressed: () => setState(() {
          _search.clear();
          _page = 0;
        }),
      );
    }
    final page = ListPage(_page, found.length);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _orders(context),
        Expanded(
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            label: 'Notes',
            child: ListView.builder(
              // Another page starts at its top.
              key: ValueKey(page.index),
              padding: EdgeInsets.only(top: isNarrow ? 0 : Space.s),
              itemCount: page.length,
              itemBuilder: (context, index) {
                final note = found[page.start + index];
                return _NoteRow(
                  note: note,
                  onPressed: () => _open(note.id),
                  // On a phone it is in the note, clear of a scrolling thumb.
                  onDelete: isNarrow ? null : () => _delete(note.id),
                );
              },
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(
            vertical: page.isOnly ? Space.l : Space.s,
          ),
          child: PageWords(
            page: page,
            singular: 'note',
            onPage: (page) => setState(() => _page = page),
          ),
        ),
      ],
    );
  }

  /// One line about the last change, or null.
  Widget? _notice(BuildContext context) {
    final isDeleted = _notes.deleted != null;
    final text = _notes.hasFailed
        ? 'This could not be saved. The disk may be full.'
        : isDeleted
        ? 'Note deleted.'
        : _notes.removed?.message ?? _message;
    if (text == null) return null;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.m,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            text,
            style: AppType.hint.copyWith(color: AppColors.of(context).inkSoft),
          ),
        ),
        if ((isDeleted || _notes.removed != null) && !_notes.hasFailed)
          WordButton('undo', onPressed: _undo, minHeight: Targets.action),
      ],
    );
  }
}

class _NoteRow extends StatelessWidget {
  const _NoteRow({required this.note, required this.onPressed, this.onDelete});

  final ZettelEntry note;
  final VoidCallback onPressed;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final row = Pressable(
      onPressed: onPressed,
      builder: (context, isHovered) => Container(
        constraints: const BoxConstraints(
          minHeight: LibraryMetrics.rowMinHeight,
        ),
        padding: const EdgeInsets.symmetric(
          vertical: LibraryMetrics.rowPadding,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          spacing: Space.l,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    note.name,
                    style: AppType.bookTitle.copyWith(
                      color: isHovered ? colors.accent : colors.ink,
                    ),
                  ),
                  if (note.excerpt.isNotEmpty)
                    Text(
                      note.excerpt,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.author.copyWith(color: colors.inkSoft),
                    ),
                ],
              ),
            ),
            Text(
              dayOf(note.changedAt),
              style: AppType.mono.copyWith(color: colors.inkFaint),
            ),
          ],
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: Space.l,
        children: [
          Expanded(child: row),
          if (onDelete case final onDelete?)
            Semantics(
              hint: note.name,
              child: WordButton(
                'delete',
                onPressed: onDelete,
                minHeight: Targets.action,
                color: colors.inkSoft,
              ),
            ),
        ],
      ),
    );
  }
}

/// `2026-12-27`, where the user is.
String dayOf(DateTime time) {
  final here = time.toLocal();
  String two(int number) => '$number'.padLeft(2, '0');
  return '${here.year}-${two(here.month)}-${two(here.day)}';
}
