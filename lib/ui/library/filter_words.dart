import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import '../../features/library/library_filter.dart';
import '../widgets/sheets.dart';
import '../widgets/word_button.dart';

/// The filters as a column of words: shelves first, then what the books are
/// about, their formats and their authors.
class FilterWords extends StatelessWidget {
  const FilterWords({
    super.key,
    required this.details,
    required this.current,
    required this.onChosen,
  });

  final Map<FilterKind, List<DetailFilter>> details;
  final LibraryFilter current;
  final ValueChanged<LibraryFilter> onChosen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final shelf in ShelfFilter.values) _word(shelf),
      for (final MapEntry(key: kind, value: filters) in details.entries)
        ..._group(context, kind, filters),
    ],
  );

  Widget _word(LibraryFilter filter) => _FilterWord(
    filter: filter,
    isCurrent: filter == current,
    onChosen: onChosen,
  );

  List<Widget> _group(
    BuildContext context,
    FilterKind kind,
    List<DetailFilter> filters,
  ) {
    // Nearly every book has another author, so only the chosen one is shown.
    final room = kind == FilterKind.author ? 0 : LibraryMetrics.filterWords;
    final shown = filters.length <= room ? filters : filters.take(room);
    final colors = AppColors.of(context);
    return [
      const SizedBox(height: LibraryMetrics.filterGroupGap),
      Text(kind.heading, style: AppType.hint.copyWith(color: colors.inkFaint)),
      const SizedBox(height: Space.xs),
      for (final filter in shown) _word(filter),
      if (current case DetailFilter(kind: final currentKind)
          when currentKind == kind && !shown.contains(current))
        _word(current),
      if (shown.length < filters.length)
        WordButton(
          room == 0 ? 'choose' : 'more',
          onPressed: () async {
            final chosen = await _showAll(context, kind, filters);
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
    FilterKind kind,
    List<DetailFilter> filters,
  ) => showPage(
    context,
    label: 'All ${kind.heading}',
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
  required Map<FilterKind, List<DetailFilter>> details,
  required LibraryFilter current,
}) => showPage(
  context,
  label: 'Library filters',
  builder: (context) => SingleChildScrollView(
    child: FilterWords(
      details: details,
      current: current,
      onChosen: Navigator.of(context).pop,
    ),
  ),
);
