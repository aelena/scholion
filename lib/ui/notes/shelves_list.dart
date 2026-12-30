import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/note_shelves.dart';
import '../../data/zettel_repository.dart';
import '../../design/tokens.dart';
import '../../features/library/library_words.dart';
import '../widgets/list_pages.dart';
import '../widgets/pressable.dart';
import '../widgets/word_button.dart';

/// The ways to go through the notes.
enum NotesOrder {
  latest('latest'),
  themes('by theme'),
  books('by book'),
  sequences('in sequence');

  const NotesOrder(this.word);

  final String word;
}

/// The notes under their themes or books, or one behind the other.
class ShelvesList extends StatefulWidget {
  const ShelvesList({
    super.key,
    required this.shelves,
    required this.order,
    required this.query,
    required this.found,
    required this.onOpen,
    required this.onOpenPassage,
    this.canOpenBook,
    this.onOpenBook,
    this.isNarrow = false,
  });

  final NoteShelves shelves;
  final NotesOrder order;

  /// What the user searches for. A theme or a book of that name shows all of
  /// its notes.
  final String query;

  /// The notes that match it. Null when it asks for nothing.
  final Set<String>? found;
  final ValueChanged<String> onOpen;

  /// Opens the book at a passage, for the note that cites it.
  final void Function(CitedPassage passage, String noteId) onOpenPassage;

  /// Whether the book with this id can be opened here.
  final bool Function(String bookId)? canOpenBook;

  /// Opens a book where the user left it.
  final ValueChanged<String>? onOpenBook;

  /// Leaves the authors out.
  final bool isNarrow;

  @override
  State<ShelvesList> createState() => _ShelvesListState();
}

class _ShelvesListState extends State<ShelvesList> {
  /// How many notes are shown of each shelf or sequence the user opened.
  final _shown = <String, int>{};

  /// Where to begin with a theme, as in the index of a box of cards.
  static const _startOfTheme = 2;

  /// The others show a little more, because their order says less about them.
  static const _start = 5;

  /// How many of [count] to show of the shelf or sequence [id]. One more is
  /// shown instead of the word that would ask for it.
  int _lengthOf(String id, int count, {int start = _start}) {
    final shown = _shown[id] ?? (widget.found == null ? start : ListPage.size);
    return count <= shown + 1 ? count : shown;
  }

  Widget _more(String id, int shown, int count) => _indented(
    1,
    WordButton(
      '${math.min(ListPage.size, count - shown)} more',
      onPressed: () => setState(() => _shown[id] = shown + ListPage.size),
      minHeight: Targets.listWord,
      style: AppType.hint,
      color: AppColors.of(context).inkSoft,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final rows = switch (widget.order) {
      NotesOrder.sequences => _sequences(context),
      NotesOrder.books => _shelves(context, widget.shelves.books),
      _ => _shelves(context, widget.shelves.themes),
    };
    if (rows.isEmpty) {
      return Align(
        alignment: Alignment.topLeft,
        child: Text(
          widget.found != null
              ? 'No note matches.'
              : 'No note continues another yet. Open a note and press '
                    '“continue”.',
          style: AppType.bodyItalic.copyWith(
            color: AppColors.of(context).inkSoft,
          ),
        ),
      );
    }
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Notes ${widget.order.word}',
      child: ListView.builder(
        padding: const EdgeInsets.only(bottom: Space.l),
        itemCount: rows.length,
        itemBuilder: (context, index) => rows[index](isFirst: index == 0),
      ),
    );
  }

  List<Widget Function({required bool isFirst})> _shelves(
    BuildContext context,
    List<Shelf> shelves,
  ) {
    final rows = <Widget Function({required bool isFirst})>[];
    final words = widget.query.toLowerCase().trim().split(RegExp(r'\s+'));
    for (final shelf in shelves) {
      final found = widget.found;
      final name = [?shelf.name, ...shelf.authors].join(' ').toLowerCase();
      final isNamed = shelf.name != null && words.every(name.contains);
      final notes = found == null || isNamed
          ? shelf.notes
          : [
              for (final it in shelf.notes)
                if (found.contains(it.note.id)) it,
            ];
      if (notes.isEmpty && !isNamed) continue;
      final length = _lengthOf(
        shelf.id,
        notes.length,
        start: shelf.themeId == null ? _start : _startOfTheme,
      );
      rows.add(
        ({required isFirst}) =>
            _heading(context, shelf, notes.length, isFirst: isFirst),
      );
      for (final (:note, :passage) in notes.take(length)) {
        rows.add(
          ({required isFirst}) => passage == null
              ? _note(context, note)
              : _noteOnBook(context, note, passage),
        );
      }
      if (length < notes.length) {
        rows.add(({required isFirst}) => _more(shelf.id, length, notes.length));
      }
    }
    return rows;
  }

  List<Widget Function({required bool isFirst})> _sequences(
    BuildContext context,
  ) {
    final sequences = <List<SequencedNote>>[];
    for (final row in widget.shelves.sequences) {
      if (row.depth == 0) sequences.add([]);
      if (widget.found?.contains(row.note.id) ?? true) sequences.last.add(row);
    }
    sequences.removeWhere((sequence) => sequence.isEmpty);
    return [
      for (final sequence in sequences)
        ...() {
          final id = sequence.first.note.id;
          final length = _lengthOf(id, sequence.length);
          return [
            for (final (index, (:note, :number, :depth))
                in sequence.take(length).indexed)
              ({required bool isFirst}) => Padding(
                padding: EdgeInsets.only(
                  top: index == 0 && !isFirst ? Space.l : 0,
                ),
                child: _note(
                  context,
                  note,
                  number: number,
                  detail: index == 0 && length < sequence.length
                      ? countOf(sequence.length, 'note')
                      : null,
                  // A search leaves gaps, and a long line of thought would
                  // leave no room for its titles.
                  depth: depth.clamp(0, NoteMetrics.deepestIndent),
                ),
              ),
            if (length < sequence.length)
              ({required bool isFirst}) => _more(id, length, sequence.length),
          ];
        }(),
    ];
  }

  Widget _indented(int depth, Widget child) => Padding(
    padding: EdgeInsets.only(left: depth * NoteMetrics.indent),
    child: child,
  );

  Widget _heading(
    BuildContext context,
    Shelf shelf,
    int count, {
    required bool isFirst,
  }) {
    final colors = AppColors.of(context);
    final name =
        shelf.name ??
        (widget.order == NotesOrder.books ? 'no book' : 'no theme');
    final onPressed = switch (widget.onOpenBook) {
      _ when shelf.themeId != null => () => widget.onOpen(shelf.themeId!),
      final onOpenBook?
          when shelf.name != null &&
              (widget.canOpenBook?.call(shelf.id) ?? true) =>
        () => onOpenBook(shelf.id),
      _ => null,
    };
    Widget text(Color color) => Text(
      name,
      style: (shelf.name == null ? AppType.bodyItalic : AppType.bookTitle)
          .copyWith(color: color),
    );
    return Container(
      margin: EdgeInsets.only(top: isFirst ? 0 : Space.m),
      padding: EdgeInsets.only(top: isFirst ? 0 : Space.m),
      decoration: isFirst
          ? null
          : BoxDecoration(
              border: Border(top: BorderSide(color: colors.line)),
            ),
      child: Semantics(
        header: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          spacing: Space.l,
          children: [
            Expanded(
              child: onPressed == null
                  ? text(shelf.name == null ? colors.inkSoft : colors.ink)
                  : Pressable(
                      onPressed: onPressed,
                      builder: (context, isHovered) =>
                          text(isHovered ? colors.accent : colors.ink),
                    ),
            ),
            if (shelf.authors.isNotEmpty && !widget.isNarrow)
              Expanded(
                child: Text(
                  shelf.authors.join(', '),
                  maxLines: 1,
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.author.copyWith(color: colors.inkSoft),
                ),
              ),
            Text(
              countOf(count, 'note'),
              style: AppType.hint.copyWith(color: colors.inkFaint),
            ),
            if (shelf.themeId == null && onPressed != null)
              WordButton(
                'open book',
                onPressed: onPressed,
                minHeight: Targets.listWord,
                color: colors.inkSoft,
              ),
          ],
        ),
      ),
    );
  }

  /// The page beside it opens the book there. An e-book has no page to name.
  Widget _noteOnBook(
    BuildContext context,
    ZettelEntry note,
    CitedPassage passage,
  ) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    spacing: Space.l,
    children: [
      Expanded(child: _note(context, note)),
      Semantics(
        hint: 'Open the book there',
        child: WordButton(
          passage.page == null ? 'in the book' : 'p. ${passage.page}',
          onPressed: () => widget.onOpenPassage(passage, note.id),
          minHeight: Targets.listWord,
          style: passage.page == null ? AppType.hint : AppType.mono,
          color: AppColors.of(context).inkSoft,
          isUnderlined: true,
        ),
      ),
    ],
  );

  Widget _note(
    BuildContext context,
    ZettelEntry note, {
    String? detail,
    String? number,
    int depth = 1,
  }) {
    final colors = AppColors.of(context);
    final mono = AppType.mono.copyWith(color: colors.inkFaint);
    return _indented(
      depth,
      Pressable(
        onPressed: () => widget.onOpen(note.id),
        builder: (context, isHovered) => Container(
          constraints: BoxConstraints(minHeight: Targets.listWord),
          alignment: Alignment.centerLeft,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: Space.m,
            children: [
              if (number != null) Text(number, style: mono),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: note.name),
                      if (note.excerpt.isNotEmpty)
                        TextSpan(
                          text: '  ${note.excerpt}',
                          style: AppType.author.copyWith(color: colors.inkSoft),
                        ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body.copyWith(
                    color: isHovered ? colors.accent : colors.ink,
                  ),
                ),
              ),
              if (detail != null) Text(detail, style: mono),
            ],
          ),
        ),
      ),
    );
  }
}
