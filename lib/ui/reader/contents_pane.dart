import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import '../../features/reading/contents_entry.dart';
import '../widgets/pressable.dart';

/// A book's table of contents. It knows nothing about the book's format.
class ContentsPane extends StatefulWidget {
  const ContentsPane({
    super.key,
    required this.entries,
    required this.current,
    required this.onChosen,
  });

  /// Null while they are being read.
  final List<ContentsEntry>? entries;

  /// The entry the user is reading in.
  final ContentsEntry? current;
  final ValueChanged<ContentsEntry> onChosen;

  @override
  State<ContentsPane> createState() => _ContentsPaneState();
}

class _ContentsPaneState extends State<ContentsPane> {
  /// The entries whose own entries are shown.
  final _open = Set<ContentsEntry>.identity();
  final _currentRow = GlobalKey();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _openFirst();
    _reveal();
    _bringIntoView();
  }

  @override
  void didUpdateWidget(ContentsPane old) {
    super.didUpdateWidget(old);
    if (!identical(old.entries, widget.entries)) {
      _open.clear();
      _openFirst();
    } else if (identical(old.current, widget.current)) {
      return;
    }
    _reveal();
    _bringIntoView();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Many books put everything under one line with their title.
  void _openFirst() {
    if (widget.entries case [final only]) _open.add(only);
  }

  void _reveal() {
    final (entries, current) = (widget.entries, widget.current);
    if (entries == null || current == null) return;
    _open.addAll(entriesAbove(entries, current));
  }

  List<(ContentsEntry, int)> get _rows {
    final rows = <(ContentsEntry, int)>[];
    void add(List<ContentsEntry> entries, int depth) {
      for (final entry in entries) {
        rows.add((entry, depth));
        if (_open.contains(entry)) add(entry.children, depth + 1);
      }
    }

    add(widget.entries ?? const [], 0);
    return rows;
  }

  void _bringIntoView() => WidgetsBinding.instance.addPostFrameCallback((
    _,
  ) async {
    if (!mounted || !_scroll.hasClients) return;
    if (_currentRow.currentContext == null) {
      // Far away, so it is not built yet. Go about there first.
      final rows = _rows;
      final index = rows.indexWhere((row) => identical(row.$1, widget.current));
      if (index < 0) return;
      final position = _scroll.position;
      _scroll.jumpTo(position.maxScrollExtent * index / rows.length);
      await WidgetsBinding.instance.endOfFrame;
    }
    final row = _currentRow.currentContext;
    if (row == null || !row.mounted) return;
    // Moves only as far as needed, and not at all when it is in sight.
    for (final policy in [
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      await Scrollable.ensureVisible(row, alignmentPolicy: policy);
      if (!row.mounted) return;
    }
  });

  @override
  Widget build(BuildContext context) {
    final entries = widget.entries;
    if (entries == null) return const SizedBox.expand();
    if (entries.isEmpty) {
      return Align(
        alignment: Alignment.topLeft,
        child: Text(
          'This book has no table of contents.',
          style: AppType.bodyItalic.copyWith(
            color: AppColors.of(context).inkSoft,
          ),
        ),
      );
    }
    final rows = _rows;
    // Room for the marks only when there is something to open.
    final hasMarks = entries.any((entry) => entry.children.isNotEmpty);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Contents',
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: RawScrollbar(
          controller: _scroll,
          thumbColor: AppColors.of(context).lineStrong,
          thickness: ReaderMetrics.scrollBarWidth,
          minThumbLength: ReaderMetrics.scrollBarMinLength,
          interactive: true,
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.only(right: Space.m),
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final (entry, depth) = rows[index];
              final isCurrent = identical(entry, widget.current);
              return KeyedSubtree(
                key: isCurrent ? _currentRow : null,
                child: _row(entry, depth, isCurrent, hasMarks),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _row(ContentsEntry entry, int depth, bool isCurrent, bool hasMarks) {
    final colors = AppColors.of(context);
    final isOpen = _open.contains(entry);
    final canGo = entry.target != null;
    void toggle() => setState(() {
      if (!_open.remove(entry)) _open.add(entry);
    });
    return Padding(
      padding: EdgeInsets.only(left: depth * ReaderMetrics.contentsIndent),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (entry.children.isNotEmpty)
            Semantics(
              expanded: isOpen,
              label: isOpen ? 'Close ${entry.title}' : 'Open ${entry.title}',
              child: Pressable(
                onPressed: toggle,
                builder: (context, isHovered) => SizedBox(
                  width: ReaderMetrics.contentsMark,
                  height: Targets.listWord,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ExcludeSemantics(
                      child: Text(
                        isOpen ? '–' : '+',
                        style: AppType.body.copyWith(
                          color: isHovered ? colors.accent : colors.inkSoft,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          else if (hasMarks)
            const SizedBox(width: ReaderMetrics.contentsMark),
          Expanded(
            child: Pressable(
              onPressed: canGo
                  ? () => widget.onChosen(entry)
                  : entry.children.isEmpty
                  ? null
                  : toggle,
              isSelected: isCurrent,
              builder: (context, isHovered) {
                final color = isHovered
                    ? colors.accent
                    : isCurrent
                    ? colors.ink
                    : colors.inkSoft;
                return Padding(
                  // One line fills a press area, and lines up with its mark.
                  padding: EdgeInsets.symmetric(
                    vertical:
                        (Targets.listWord -
                            AppType.body.fontSize! * AppType.body.height!) /
                        2,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    spacing: Space.m,
                    children: [
                      Expanded(
                        child: Text(
                          entry.title,
                          style: AppType.body.copyWith(
                            color: color,
                            decoration: isCurrent
                                ? TextDecoration.underline
                                : null,
                            decorationColor: color,
                          ),
                        ),
                      ),
                      Text(
                        entry.place,
                        style: AppType.mono.copyWith(color: colors.inkFaint),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
