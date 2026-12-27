import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import '../../features/library/library_filter.dart';
import '../widgets/sheets.dart';
import '../widgets/word_button.dart';

/// The filters as a column of words: shelves first, then projects, what the
/// books are about, their formats and their authors.
class FilterWords extends StatelessWidget {
  const FilterWords({
    super.key,
    required this.projects,
    required this.details,
    required this.current,
    required this.onChosen,
    this.onNewProject,
  });

  final List<ProjectFilter> projects;
  final Map<FilterKind, List<DetailFilter>> details;
  final LibraryFilter current;
  final ValueChanged<LibraryFilter> onChosen;

  /// Asks for a new project.
  final VoidCallback? onNewProject;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final shelf in ShelfFilter.values) _word(shelf),
      // Even without any, or nobody would know that there can be some.
      if (projects.isNotEmpty || onNewProject != null)
        ..._group(context, 'projects', projects),
      if (onNewProject case final onNew?)
        Semantics(
          hint: 'Start a project',
          child: WordButton(
            'new',
            onPressed: onNew,
            minHeight: Targets.listWord,
            style: AppType.bodyItalic,
            color: AppColors.of(context).inkSoft,
          ),
        ),
      for (final MapEntry(key: kind, value: filters) in details.entries)
        ..._group(
          context,
          kind.heading,
          filters,
          // Nearly every book has another author, so only the chosen one is
          // shown.
          room: kind == FilterKind.author ? 0 : LibraryMetrics.filterWords,
        ),
    ],
  );

  Widget _word(LibraryFilter filter) => _FilterWord(
    filter: filter,
    isCurrent: filter == current,
    onChosen: onChosen,
  );

  List<Widget> _group(
    BuildContext context,
    String heading,
    List<LibraryFilter> filters, {
    int room = LibraryMetrics.filterWords,
  }) {
    final shown = filters.take(room);
    final colors = AppColors.of(context);
    return [
      const SizedBox(height: LibraryMetrics.filterGroupGap),
      Text(heading, style: AppType.hint.copyWith(color: colors.inkFaint)),
      const SizedBox(height: Space.xs),
      for (final filter in shown) _word(filter),
      if (filters.contains(current) && !shown.contains(current)) _word(current),
      if (shown.length < filters.length)
        WordButton(
          room == 0 ? 'choose' : 'more',
          onPressed: () async {
            final chosen = await _showAll(context, heading, filters);
            if (chosen != null) onChosen(chosen);
          },
          minHeight: Targets.listWord,
          style: AppType.bodyItalic,
          color: colors.inkSoft,
        ),
    ];
  }

  Future<LibraryFilter?> _showAll(
    BuildContext context,
    String heading,
    List<LibraryFilter> filters,
  ) => showPage(
    context,
    label: 'All $heading',
    builder: (context) => ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: filters.length,
      itemBuilder: (_, index) => Align(
        alignment: Alignment.centerLeft,
        child: _FilterWord(
          filter: filters[index],
          isCurrent: filters[index] == current,
          onChosen: Navigator.of(context).pop,
        ),
      ),
    ),
  );
}

class _FilterWord extends StatelessWidget {
  const _FilterWord({
    required this.filter,
    required this.isCurrent,
    required this.onChosen,
  });

  final LibraryFilter filter;
  final bool isCurrent;
  final ValueChanged<LibraryFilter> onChosen;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return WordButton(
      filter.label,
      onPressed: () => onChosen(filter),
      minHeight: Targets.listWord,
      style: AppType.body,
      color: isCurrent ? colors.ink : colors.inkSoft,
      isUnderlined: isCurrent,
      isSelected: isCurrent,
    );
  }
}

/// Opens the filters as a full-screen sheet of words. Returns the choice, or
/// null when it was closed without one.
Future<LibraryFilter?> showFilterSheet(
  BuildContext context, {
  required List<ProjectFilter> projects,
  required Map<FilterKind, List<DetailFilter>> details,
  required LibraryFilter current,
  VoidCallback? onNewProject,
}) => showPage(
  context,
  label: 'Library filters',
  builder: (context) => SingleChildScrollView(
    child: FilterWords(
      projects: projects,
      details: details,
      current: current,
      onChosen: Navigator.of(context).pop,
      onNewProject: onNewProject == null
          ? null
          : () {
              Navigator.of(context).pop();
              onNewProject();
            },
    ),
  ),
);
