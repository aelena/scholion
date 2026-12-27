import 'package:material_ui/material_ui.dart';

import '../../data/idea_graph.dart';
import '../../design/tokens.dart';
import '../widgets/pressable.dart';
import 'graph_place.dart';
import 'graph_words.dart';

/// Everything in the graph as text, one theme after the other. Unlike the
/// drawing it leaves nothing out.
class GraphList extends StatefulWidget {
  const GraphList({
    super.key,
    required this.graph,
    required this.theme,
    required this.pick,
    required this.onPick,
  });

  final IdeaGraph graph;

  /// Only this theme, or all of them when it is null.
  final String? theme;
  final GraphPick? pick;
  final ValueChanged<GraphPick> onPick;

  @override
  State<GraphList> createState() => _GraphListState();
}

/// One line of the list. [under] is the note it stands below.
sealed class _Row {
  const _Row();
}

class _NoteRow extends _Row {
  const _NoteRow(this.note);
  final GraphNote note;
}

class _LinkRow extends _Row {
  const _LinkRow(this.link, {required this.isBack});
  final GraphLink link;
  final bool isBack;
}

class _QuoteRow extends _Row {
  const _QuoteRow(this.quote, {required this.under});
  final String quote;
  final GraphNote under;
}

class _GraphListState extends State<GraphList> {
  late List<_Row> _rows = _list();

  @override
  void didUpdateWidget(GraphList old) {
    super.didUpdateWidget(old);
    if (old.graph != widget.graph || old.theme != widget.theme) _rows = _list();
  }

  List<_Row> _list() {
    final graph = widget.graph;
    final only = widget.theme;
    return [
      for (final note in [
        if (only == null) ...[...graph.themes, ...graph.others],
        if (only != null) ?graph.note(only),
      ]) ...[
        _NoteRow(note),
        for (final link in graph.linksFrom(note.id))
          _LinkRow(link, isBack: false),
        for (final link in graph.linksTo(note.id)) _LinkRow(link, isBack: true),
        for (final quote in note.quotes) _QuoteRow(quote, under: note),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: 'Ideas',
    child: ListView.builder(
      padding: const EdgeInsets.only(bottom: Space.l),
      itemCount: _rows.length,
      itemBuilder: (context, index) => switch (_rows[index]) {
        _NoteRow(:final note) => _note(context, note, isFirst: index == 0),
        _LinkRow(:final link, :final isBack) => _link(context, link, isBack),
        _QuoteRow(:final quote, :final under) => _quote(context, quote, under),
      },
    ),
  );

  Widget _row(
    BuildContext context, {
    required GraphPick pick,
    required Widget Function(Color color) child,
    bool isIndented = true,
  }) {
    final colors = AppColors.of(context);
    final isPicked = widget.pick == pick;
    return Padding(
      padding: EdgeInsets.only(left: isIndented ? GraphMetrics.listIndent : 0),
      child: Pressable(
        onPressed: () => widget.onPick(pick),
        isSelected: isPicked,
        builder: (context, isHovered) => Container(
          constraints: BoxConstraints(minHeight: Targets.action),
          alignment: Alignment.centerLeft,
          child: child(isPicked || isHovered ? colors.accent : colors.ink),
        ),
      ),
    );
  }

  Widget _note(BuildContext context, GraphNote note, {required bool isFirst}) {
    final colors = AppColors.of(context);
    return Container(
      margin: EdgeInsets.only(top: isFirst ? 0 : Space.l),
      padding: EdgeInsets.only(top: isFirst ? 0 : Space.m),
      decoration: isFirst
          ? null
          : BoxDecoration(
              border: Border(top: BorderSide(color: colors.line)),
            ),
      child: _row(
        context,
        pick: pickOf(note.id),
        isIndented: false,
        child: (color) => Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          spacing: Space.l,
          children: [
            Expanded(
              child: Text(
                note.name,
                style: AppType.bookTitle.copyWith(color: color),
              ),
            ),
            Text(
              note.isTheme ? widget.graph.labelOf(note) : 'your note',
              style: (note.isTheme ? AppType.mono : AppType.hint).copyWith(
                color: colors.inkFaint,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// `extends habit`, or `Attention is a choice contradicts this`.
  Widget _link(BuildContext context, GraphLink link, bool isBack) {
    final soft = AppColors.of(context).inkSoft;
    final other = widget.graph.note(isBack ? link.from : link.to)!.name;
    return _row(
      context,
      pick: (id: link.from, linkedTo: link.to),
      child: (color) => Text.rich(
        TextSpan(
          children: [
            if (isBack) TextSpan(text: '$other '),
            TextSpan(
              text: '${link.relation.verb}${isBack ? ' this' : ' '}',
              style: AppType.bodyItalic.copyWith(color: soft),
            ),
            if (!isBack) TextSpan(text: other),
          ],
        ),
        style: AppType.body.copyWith(color: color),
      ),
    );
  }

  Widget _quote(BuildContext context, String quote, GraphNote under) {
    final colors = AppColors.of(context);
    final passage = widget.graph.passage(quote)!;
    final also = [
      for (final theme in widget.graph.themesOf(quote))
        if (theme.id != under.id) theme.name,
    ];
    return _row(
      context,
      pick: pickOf(quote),
      child: (color) => Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: Space.l,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  passage.line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body.copyWith(color: color),
                ),
                if (also.isNotEmpty)
                  Text(
                    'also ${also.join(', ')}',
                    style: AppType.hint.copyWith(color: colors.inkFaint),
                  ),
              ],
            ),
          ),
          Text(
            passage.by,
            style: AppType.hint.copyWith(color: colors.inkFaint),
          ),
        ],
      ),
    );
  }
}
