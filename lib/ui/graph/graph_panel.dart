import 'package:material_ui/material_ui.dart';

import '../../data/idea_graph.dart';
import '../../data/note_text.dart';
import '../../data/zettel.dart';
import '../../data/zettel_repository.dart';
import '../../design/tokens.dart';
import '../../features/graph/graph_layout.dart';
import '../../features/library/library_words.dart';
import '../../features/zettels/notes_controller.dart';
import '../notes/note_chooser.dart';
import '../widgets/pressable.dart';
import '../widgets/word_button.dart';
import 'graph_place.dart';
import 'graph_words.dart';

/// What the user chose in the graph or its list, and all that can be done with
/// it. The same in both.
class GraphPanel extends StatelessWidget {
  const GraphPanel({
    super.key,
    required this.graph,
    required this.notes,
    required this.place,
    required this.suggestions,
    required this.onOpenNote,
    required this.onOpenPassage,
    required this.onRemoved,
    required this.listsQuotes,
  });

  final IdeaGraph graph;
  final NotesController notes;
  final GraphPlace place;

  /// For the theme that is chosen.
  final List<Suggestion> suggestions;
  final ValueChanged<String> onOpenNote;

  /// Opens the book of a passage, which the note [noteId] cites.
  final void Function(CitedPassage passage, String noteId) onOpenPassage;

  /// Something was removed, which can be undone for a while.
  final VoidCallback onRemoved;

  /// Also lists the quotes of a theme, where the drawing has only dots.
  final bool listsQuotes;

  static const _bodyLines = 12;

  void _open(String id) => (graph.note(id)?.isTheme ?? false)
      ? place.openTheme(id)
      : place.choose(pickOf(id));

  @override
  Widget build(BuildContext context) {
    final pick = place.pick;
    final sections = switch (pick) {
      null => null,
      (:final id, linkedTo: null) => switch ((
        graph.note(id),
        graph.passage(id),
      )) {
        (final note?, _) => _note(context, note),
        (_, final quote?) => _quote(context, quote),
        _ => null,
      },
      (:final id, :final linkedTo?) => switch (graph.link(id, linkedTo)) {
        final link? => _link(context, link),
        null => null,
      },
    };
    if (sections == null) {
      return Text(
        'Choose a theme, a quote or a word on a line.',
        style: AppType.hint.copyWith(color: AppColors.of(context).inkFaint),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: sections,
    );
  }

  // A quote.

  List<Widget> _quote(BuildContext context, CitedPassage quote) {
    final colors = AppColors.of(context);
    final id = quote.annotationId;
    final themes = graph.themesOf(id);
    final others = graph.notesOf(id);
    final wash = quote.color;
    return [
      Text(
        quote.line,
        style: AppType.body.copyWith(
          color: colors.ink,
          backgroundColor: wash == null ? null : colors.markWashes.of(wash),
        ),
      ),
      const SizedBox(height: Space.m),
      Text(
        [
          quote.bookTitle,
          quote.authors.join(', '),
        ].where((part) => part.isNotEmpty).join(', '),
        style: AppType.author.copyWith(color: colors.inkSoft),
      ),
      Text(
        [if (quote.page != null) 'page ${quote.page}', ?wash?.name].join(' · '),
        style: AppType.mono.copyWith(color: colors.inkFaint),
      ),
      const SizedBox(height: Space.s),
      Wrap(
        spacing: LibraryMetrics.actionGap,
        children: [
          if ([...themes, ...others].firstOrNull case final note?)
            _word('open in book', () => onOpenPassage(quote, note.id)),
          _word('new note', () {
            final note = notes.addFromPassage(quote);
            if (note != null) onOpenNote(note.id);
          }, color: colors.inkSoft),
        ],
      ),
      _section(context, themes.length == 1 ? 'theme' : 'themes', [
        for (final theme in themes)
          _entry(
            context,
            theme.name,
            onPressed: () => place.openTheme(theme.id),
            word: 'remove',
            wordHint: 'Remove the quote from this theme',
            onWord: () {
              notes.uncite(theme.id, id);
              onRemoved();
            },
          ),
        _word('add a theme', () async {
          final chosen = await chooseTheme(
            context,
            notes,
            except: {for (final theme in themes) theme.id},
          );
          if (chosen == null) return;
          if (chosen.id case final theme?) {
            notes.citePassage(theme, quote);
          } else {
            notes.addFromPassage(quote, title: chosen.title, isTheme: true);
          }
        }, color: colors.inkSoft),
      ]),
      if (others.isNotEmpty)
        _section(context, 'in your notes', [
          for (final note in others)
            _entry(
              context,
              note.name,
              onPressed: () => place.choose(pickOf(note.id)),
            ),
        ]),
    ];
  }

  // A theme or another note.

  List<Widget> _note(BuildContext context, GraphNote note) {
    final colors = AppColors.of(context);
    final body = excerptOf(
      notes.byId(note.id)?.body ?? '',
      titleOf: (id) => notes.entry(id)?.title,
    );
    final links = graph.linksFrom(note.id);
    final backlinks = graph.linksTo(note.id);
    final sharing = graph.sharing(note);
    return [
      Text(note.name, style: AppType.detailTitle.copyWith(color: colors.ink)),
      if (note.isTheme) ...[
        const SizedBox(height: Space.s),
        Text(
          graph.labelOf(note),
          style: AppType.mono.copyWith(color: colors.inkFaint),
        ),
      ],
      if (body.isNotEmpty) ...[
        const SizedBox(height: Space.m),
        Text(
          body,
          maxLines: _bodyLines,
          overflow: TextOverflow.ellipsis,
          style: AppType.body.copyWith(color: colors.ink),
        ),
      ],
      const SizedBox(height: Space.s),
      _word('open note', () => onOpenNote(note.id)),
      _section(context, 'linked notes', [
        for (final link in links)
          _entry(
            context,
            graph.note(link.to)!.name,
            onPressed: () => _open(link.to),
            word: link.relation.label,
            wordHint: 'Change how they are linked',
            onWord: () => place.choose((id: link.from, linkedTo: link.to)),
          ),
        _word('link a note', () async {
          final chosen = await chooseNote(
            context,
            notes,
            except: {note.id, for (final link in links) link.to},
          );
          if (chosen == null) return;
          final to =
              chosen.id ??
              (chosen.isTheme
                      ? notes.addTheme(chosen.title)
                      : notes.add(title: chosen.title))
                  ?.id;
          if (to == null) return;
          notes.link(note.id, to, LinkRelation.related);
          // Its five words come next.
          place.choose((id: note.id, linkedTo: to));
        }, color: colors.inkSoft),
      ]),
      if (backlinks.isNotEmpty)
        _section(context, 'linked from', [
          for (final link in backlinks)
            _entry(
              context,
              graph.note(link.from)!.name,
              onPressed: () => _open(link.from),
              word: link.relation.label,
              wordHint: 'Change how they are linked',
              onWord: () => place.choose((id: link.from, linkedTo: link.to)),
            ),
        ]),
      if (note.isTheme && sharing.isNotEmpty)
        _section(context, 'shares quotes with', [
          for (final (:theme, :count) in sharing)
            _entry(
              context,
              theme.name,
              onPressed: () => place.openTheme(theme.id),
              end: countOf(count, 'quote'),
            ),
        ]),
      if (note.isTheme && suggestions.isNotEmpty)
        _section(context, 'suggested', [
          for (final suggestion in suggestions)
            _suggestion(context, note, suggestion),
        ]),
      if (note.quotes.isNotEmpty && (listsQuotes || !note.isTheme))
        _section(context, note.isTheme ? 'quotes' : 'from the margin', [
          for (final quote
              in graph.bestQuotes(note).take(GraphLayout.mostQuotes))
            _entry(
              context,
              graph.passage(quote)!.line,
              onPressed: () => place.choose(pickOf(quote)),
              end: graph.passage(quote)!.by,
            ),
          if (note.quotes.length > GraphLayout.mostQuotes)
            _word('all in the list', () {
              place
                ..openTheme(note.id)
                ..showList(true);
            }, color: colors.inkSoft),
        ]),
    ];
  }

  Widget _suggestion(
    BuildContext context,
    GraphNote theme,
    Suggestion suggestion,
  ) {
    final colors = AppColors.of(context);
    final (:passage, :words) = suggestion;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: Space.s),
        Text(passage.start, style: AppType.body.copyWith(color: colors.ink)),
        Text(
          '${passage.by}, shares '
          '${words.length == 1 ? 'the word' : 'the words'} '
          '${words.take(3).map((word) => '“$word”').join(', ')}',
          style: AppType.hint.copyWith(color: colors.inkFaint),
        ),
        Wrap(
          spacing: LibraryMetrics.actionGap,
          children: [
            _word('keep', () => notes.citePassage(theme.id, passage)),
            _word(
              'dismiss',
              () => notes.dismiss(passage.annotationId, themeId: theme.id),
              color: colors.inkSoft,
            ),
          ],
        ),
      ],
    );
  }

  // A link between two notes.

  List<Widget> _link(BuildContext context, GraphLink link) {
    final colors = AppColors.of(context);
    Widget end(String id) => WordButton(
      graph.note(id)!.name,
      onPressed: () => _open(id),
      minHeight: Targets.listWord,
      style: AppType.bookTitle,
    );
    return [
      end(link.from),
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: NoteMetrics.indent,
          vertical: Space.m,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final relation in LinkRelation.values)
              WordButton(
                relation.verb,
                onPressed: () => notes.link(link.from, link.to, relation),
                minHeight: Targets.action,
                style: AppType.bodyItalic,
                color: relation == link.relation ? colors.ink : colors.inkSoft,
                isUnderlined: relation == link.relation,
                isSelected: relation == link.relation,
              ),
          ],
        ),
      ),
      end(link.to),
      _section(context, null, [
        _word('remove link', () {
          notes.unlink(link.from, link.to);
          _open(link.from);
          onRemoved();
        }, color: colors.inkSoft),
      ]),
    ];
  }

  // Parts.

  static Widget _word(String word, VoidCallback onPressed, {Color? color}) =>
      WordButton(
        word,
        onPressed: onPressed,
        minHeight: Targets.action,
        color: color,
      );

  Widget _section(BuildContext context, String? heading, List<Widget> rows) {
    final colors = AppColors.of(context);
    return Container(
      margin: const EdgeInsets.only(top: Space.m),
      padding: const EdgeInsets.only(top: Space.m),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (heading != null)
            Semantics(
              header: true,
              child: Text(
                heading,
                style: AppType.hint.copyWith(color: colors.inkFaint),
              ),
            ),
          ...rows,
        ],
      ),
    );
  }

  /// A name that leads somewhere, and at the end a word that does something or
  /// only says something.
  Widget _entry(
    BuildContext context,
    String name, {
    required VoidCallback onPressed,
    String? word,
    String? wordHint,
    VoidCallback? onWord,
    String? end,
  }) {
    final colors = AppColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: Space.m,
      children: [
        Expanded(
          child: Pressable(
            onPressed: onPressed,
            builder: (context, isHovered) => Container(
              constraints: BoxConstraints(minHeight: Targets.action),
              alignment: Alignment.centerLeft,
              child: Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppType.body.copyWith(
                  color: isHovered ? colors.accent : colors.ink,
                ),
              ),
            ),
          ),
        ),
        if (word != null)
          Semantics(
            hint: wordHint,
            child: WordButton(
              word,
              onPressed: onWord,
              minHeight: Targets.action,
              style: AppType.hint,
              color: colors.inkFaint,
              alignment: Alignment.centerRight,
            ),
          ),
        if (end != null)
          Text(end, style: AppType.hint.copyWith(color: colors.inkFaint)),
      ],
    );
  }
}
