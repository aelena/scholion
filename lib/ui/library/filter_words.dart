import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import '../../features/library/library_filter.dart';
import '../widgets/word_button.dart';

/// The filters as a column of words: shelves first, then topics.
class FilterWords extends StatelessWidget {
  const FilterWords({
    super.key,
    required this.topics,
    required this.current,
    required this.onChosen,
  });

  final List<TopicFilter> topics;
  final LibraryFilter current;
  final ValueChanged<LibraryFilter> onChosen;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    Widget word(LibraryFilter filter) => WordButton(
      filter.label,
      onPressed: () => onChosen(filter),
      minHeight: Targets.listWord,
      style: AppType.body,
      color: filter == current ? colors.ink : colors.inkSoft,
      isUnderlined: filter == current,
      isSelected: filter == current,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final shelf in ShelfFilter.values) word(shelf),
        if (topics.isNotEmpty) ...[
          const SizedBox(height: LibraryMetrics.filterGroupGap),
          Text('topics', style: AppType.hint.copyWith(color: colors.inkFaint)),
          const SizedBox(height: Space.xs),
          for (final topic in topics) word(topic),
        ],
      ],
    );
  }
}

/// Opens the filters as a full-screen sheet of words. Returns the choice, or
/// null when it was closed without one.
Future<LibraryFilter?> showFilterSheet(
  BuildContext context, {
  required List<TopicFilter> topics,
  required LibraryFilter current,
}) {
  final fade = Motion.fadeOf(context);
  return Navigator.of(context).push(
    PageRouteBuilder<LibraryFilter>(
      transitionDuration: fade,
      reverseTransitionDuration: fade,
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
      pageBuilder: (context, _, _) => Scaffold(
        body: SafeArea(
          minimum: const EdgeInsets.fromLTRB(
            Space.l,
            LibraryMetrics.phoneTop,
            Space.l,
            LibraryMetrics.phoneBottom,
          ),
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            namesRoute: true,
            label: 'Library filters',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: FilterWords(
                      topics: topics,
                      current: current,
                      onChosen: Navigator.of(context).pop,
                    ),
                  ),
                ),
                WordButton(
                  'close',
                  onPressed: Navigator.of(context).pop,
                  minHeight: Targets.action,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
