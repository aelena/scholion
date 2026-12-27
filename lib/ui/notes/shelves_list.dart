import 'package:material_ui/material_ui.dart';

import '../../data/note_shelves.dart';
import '../../data/zettel_repository.dart';
import '../../design/tokens.dart';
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
  });

  final NoteShelves shelves;
  final NotesOrder order;

  /// What the user searches for. A theme or a book of that name shows all of
  /// its notes.
  final String query;

  /// The notes that match it. Null when it asks for nothing.
  final Set<String>? found;
  final ValueChanged<String> onOpen;

  @override
  State<ShelvesList> createState() => _ShelvesListState();
}

class _ShelvesListState extends State<ShelvesList> {
  /// The shelves that show all of their notes.
  final _open = <Shelf>{};

  /// Where to begin with a theme, as in the index of a box of cards.
  static const _starting = 2;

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
      // An index gives a few places to start, not everything.
      final isCut =
          shelf.themeId != null &&
          found == null &&
          notes.length > _starting + 1 &&
          !_open.contains(shelf);
      rows.add(
        ({required isFirst}) => _heading(context, shelf, isFirst: isFirst),
      );
      for (final (:note, :page) in isCut ? notes.take(_starting) : notes) {
        rows.add(
          ({required isFirst}) =>
              _note(context, note, detail: page == null ? null : 'p. $page'),
        );
      }
      if (isCut) {
        rows.add(
          ({required isFirst}) => _indented(
            1,
            WordButton(
              'all ${notes.length} notes',
              onPressed: () => setState(() => _open.add(shelf)),
              minHeight: Targets.listWord,
              style: AppType.hint,
              color: AppColors.of(context).inkSoft,
            ),
          ),
        );
      }
    }
    return rows;
  }

  List<Widget Function({required bool isFirst})> _sequences(
    BuildContext context,
  ) => [
    for (final (:note, :number, :depth) in widget.shelves.sequences)
      if (widget.found?.contains(note.id) ?? true)
        ({required isFirst}) => Padding(
          padding: EdgeInsets.only(top: depth == 0 && !isFirst ? Space.l : 0),
          child: _note(
            context,
            note,
            number: number,
            // A search leaves gaps, and a long line of thought would leave no
            // room for its titles.
            depth: depth.clamp(0, NoteMetrics.deepestIndent),
          ),
        ),
  ];

  Widget _indented(int depth, Widget child) => Padding(
    padding: EdgeInsets.only(left: depth * NoteMetrics.indent),
    child: child,
  );

  Widget _heading(BuildContext context, Shelf shelf, {required bool isFirst}) {
    final colors = AppColors.of(context);
    final name =
        shelf.name ??
        (widget.order == NotesOrder.books ? 'no book' : 'no theme');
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
              child: shelf.themeId == null
                  ? text(shelf.name == null ? colors.inkSoft : colors.ink)
                  : Pressable(
                      onPressed: () => widget.onOpen(shelf.themeId!),
                      builder: (context, isHovered) =>
                          text(isHovered ? colors.accent : colors.ink),
                    ),
            ),
            if (shelf.authors.isNotEmpty)
              Expanded(
                child: Text(
                  shelf.authors.join(', '),
                  maxLines: 1,
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.author.copyWith(color: colors.inkSoft),
                ),
              ),
          ],
        ),
      ),
    );
  }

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
