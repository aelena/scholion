import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/idea_graph.dart';
import '../../data/zettel_repository.dart';
import '../../design/tokens.dart';
import '../../features/graph/graph_drawing.dart';
import '../../features/zettels/notes_controller.dart';
import '../library/book_list.dart';
import '../widgets/word_button.dart';
import 'graph_items.dart';
import 'graph_list.dart';
import 'graph_map.dart';
import 'graph_panel.dart';
import 'graph_place.dart';
import 'graph_words.dart';

/// The notes as a graph of ideas: drawn or as a list, with the details of what
/// is chosen beside it or, on a phone, below it.
class GraphView extends StatefulWidget {
  const GraphView({
    super.key,
    required this.notes,
    required this.place,
    required this.onNewTheme,
    required this.onOpenNote,
    required this.onOpenPassage,
    required this.onRemoved,
  });

  final NotesController notes;
  final GraphPlace place;
  final VoidCallback onNewTheme;
  final ValueChanged<String> onOpenNote;
  final Future<void> Function(CitedPassage passage, String noteId)
  onOpenPassage;
  final VoidCallback onRemoved;

  @override
  State<GraphView> createState() => _GraphViewState();
}

class _GraphViewState extends State<GraphView> {
  late IdeaGraph _graph = widget.notes.ideas();

  /// What the drawing and the suggestions were last made for.
  (IdeaGraph, String?, bool, TextScaler)? _drawnFor;
  late GraphItems _items;
  late GraphDrawing _drawing;
  (IdeaGraph, String?)? _suggestedFor;
  var _suggestions = const <Suggestion>[];

  final _panel = FocusNode(canRequestFocus: false, skipTraversal: true);
  FocusNode? _before;

  GraphPlace get _place => widget.place;

  @override
  void initState() {
    super.initState();
    widget.notes.addListener(_read);
    _place.addListener(_onMoved);
    _keepPlace();
  }

  @override
  void dispose() {
    widget.notes.removeListener(_read);
    _place.removeListener(_onMoved);
    _panel.dispose();
    super.dispose();
  }

  void _onMoved() => setState(() {});

  void _read() => setState(() {
    _graph = widget.notes.ideas();
    _keepPlace();
  });

  /// Leaves a theme that is gone, or is one no longer.
  void _keepPlace() {
    final theme = _place.theme;
    if (theme == null || (_graph.note(theme)?.isTheme ?? false)) return;
    // Its listeners must not be told while this one is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _place.showAll();
    });
  }

  String? get _theme => switch (_place.theme) {
    final id? when _graph.note(id)?.isTheme ?? false => id,
    _ => null,
  };

  List<Suggestion> get _suggested {
    final pick = _place.pick;
    final chosen = pick?.linkedTo == null ? _graph.note(pick?.id ?? '') : null;
    final id = _theme ?? (chosen != null && chosen.isTheme ? chosen.id : null);
    if (_suggestedFor != (_graph, id)) {
      _suggestedFor = (_graph, id);
      _suggestions = id == null ? const [] : widget.notes.suggestFor(id);
    }
    return _suggestions;
  }

  void _draw({required bool isPhone}) {
    final now = (_graph, _theme, isPhone, MediaQuery.textScalerOf(context));
    if (now == _drawnFor) return;
    _drawnFor = now;
    _items = GraphItems(graph: _graph, isPhone: isPhone, textScaler: now.$4);
    _drawing = _items.draw(
      _theme,
      suggestion: _theme == null ? null : _suggested.firstOrNull,
    );
  }

  Future<void> _openPassage(CitedPassage passage, String noteId) async {
    await widget.onOpenPassage(passage, noteId);
    // A highlight may have another colour now.
    if (mounted) _read();
  }

  /// With the keys, the details are what comes next. Escape goes back.
  void _chooseInList(GraphPick pick) {
    _place.choose(pick);
    if (FocusManager.instance.highlightMode != FocusHighlightMode.traditional) {
      return;
    }
    _before = FocusManager.instance.primaryFocus;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _panel.traversalDescendants.firstOrNull?.requestFocus();
    });
  }

  void _leavePanel() {
    if (_before case final before? when before.context != null) {
      before.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_graph.themes.isEmpty) {
      return EmptyLibrary(
        sentence:
            'No themes yet. A theme gathers quotes about one idea from '
            'all your books.',
        action: 'new theme',
        onPressed: widget.onNewTheme,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final isLow = size.height < LibraryMetrics.minPaneHeight;
        final isBelow = size.width < LibraryMetrics.mediumFrom && !isLow;
        final isPhone = size.width < LibraryMetrics.mediumFrom || isLow;
        final theme = _theme;
        final main = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (theme != null)
              WordButton(
                'all themes',
                onPressed: _place.showAll,
                minHeight: Targets.action,
                color: AppColors.of(context).inkSoft,
              )
            else
              Container(
                constraints: BoxConstraints(minHeight: Targets.action),
                alignment: Alignment.centerLeft,
                child: Text(
                  _graph.label,
                  style: AppType.hint.copyWith(
                    color: AppColors.of(context).inkFaint,
                  ),
                ),
              ),
            Expanded(
              child: SizedBox(
                width: double.infinity,
                child: _place.isList
                    ? GraphList(
                        graph: _graph,
                        theme: theme,
                        pick: _place.pick,
                        onPick: _chooseInList,
                      )
                    : _map(context, isPhone: isPhone),
              ),
            ),
          ],
        );
        final panel = CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): _leavePanel,
          },
          child: Focus(
            focusNode: _panel,
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              label: 'Details',
              child: SingleChildScrollView(
                key: ValueKey(_place.pick),
                padding: isBelow
                    ? const EdgeInsets.only(top: Space.l, bottom: Space.m)
                    : const EdgeInsets.only(
                        left: GraphMetrics.panelPadding,
                        bottom: Space.xl,
                      ),
                child: GraphPanel(
                  graph: _graph,
                  notes: widget.notes,
                  place: _place,
                  suggestions: _suggested,
                  onOpenNote: widget.onOpenNote,
                  onOpenPassage: _openPassage,
                  onRemoved: widget.onRemoved,
                  listsQuotes: isPhone && !_place.isList,
                ),
              ),
            ),
          ),
        );
        final colors = AppColors.of(context);
        if (isBelow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: main),
              if (_place.pick != null)
                Container(
                  constraints: BoxConstraints(
                    maxHeight: size.height * GraphMetrics.sheetShare,
                  ),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: colors.lineStrong)),
                  ),
                  child: panel,
                ),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: main),
            const SizedBox(width: Space.l),
            Container(
              width: GraphMetrics.panelWidth,
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: colors.line)),
              ),
              child: panel,
            ),
          ],
        );
      },
    );
  }

  Widget _map(BuildContext context, {required bool isPhone}) {
    _draw(isPhone: isPhone);
    final theme = _theme;
    final suggestion = theme == null || isPhone ? null : _suggested.firstOrNull;
    return AnimatedSwitcher(
      duration: Motion.fadeOf(context),
      child: GraphMap(
        key: ValueKey((theme, isPhone)),
        drawing: _drawing,
        items: _items,
        pick: _place.pick,
        onPick: _place.choose,
        onOpenTheme: _place.openTheme,
        suggestion: suggestion,
        onKeep: () => widget.notes.citePassage(theme!, suggestion!.passage),
        onDismiss: () => widget.notes.dismiss(
          suggestion!.passage.annotationId,
          themeId: theme!,
        ),
      ),
    );
  }
}
