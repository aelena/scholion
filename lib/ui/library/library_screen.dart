import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app_name.dart';
import '../../design/tokens.dart';
import '../../features/library/book.dart';
import '../../features/library/library_filter.dart';
import '../../features/library/library_words.dart';
import '../widgets/word_button.dart';
import 'book_details.dart';
import 'book_list.dart';
import 'filter_words.dart';

/// The library, in one of three layouts:
///
/// - wide: filters, list and details side by side, as in the approved screens;
/// - medium, such as an upright tablet: list and details, with the filters
///   behind a word;
/// - phone: the list alone, with a row of words at the bottom.
///
/// Importing, opening and editing arrive in Milestone 1, notes in Milestone 4.
/// Until then those words are drawn but announced as unavailable.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.books, this.syncStatus = ''});

  final List<Book> books;
  final String syncStatus;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  LibraryFilter _filter = ShelfFilter.all;
  String _query = '';
  Book? _selected;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Book> get _visible {
    final query = _query.trim().toLowerCase();
    return [
      for (final book in widget.books)
        if (_filter.matches(book) &&
            '${book.title}\n${book.authorLine}'.toLowerCase().contains(query))
          book,
    ];
  }

  void _setFilter(LibraryFilter filter) => setState(() => _filter = filter);

  void _showAll() => setState(() {
    _filter = ShelfFilter.all;
    _query = '';
    _search.clear();
  });

  Future<void> _chooseFilter() async {
    final chosen = await showFilterSheet(
      context,
      topics: topicsOf(widget.books),
      current: _filter,
    );
    if (chosen != null && mounted) _setFilter(chosen);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: LayoutBuilder(
      builder: (context, constraints) {
        // Larger text needs more room, so it moves to a simpler layout sooner.
        final scale = math.max(
          1,
          MediaQuery.textScalerOf(context).scale(AppType.body.fontSize!) /
              AppType.body.fontSize!,
        );
        final width = constraints.maxWidth / scale;
        if (width < LibraryMetrics.mediumFrom ||
            constraints.maxHeight < LibraryMetrics.minPaneHeight) {
          return _phone(context);
        }
        return _panes(
          context,
          isWide: width >= LibraryMetrics.wideFrom,
          isRoomy: width >= LibraryMetrics.roomyFrom,
        );
      },
    ),
  );

  Widget _panes(
    BuildContext context, {
    required bool isWide,
    required bool isRoomy,
  }) {
    final colors = AppColors.of(context);
    final visible = _visible;
    final selected = visible.contains(_selected)
        ? _selected
        : visible.firstOrNull;
    final safe = MediaQuery.paddingOf(context);
    final side = isRoomy ? LibraryMetrics.marginRoomy : Space.xl;
    final gap = isRoomy ? Space.xxl : Space.xl;
    final hint = AppType.hint.copyWith(color: colors.inkFaint);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        math.max(side, safe.left),
        math.max(LibraryMetrics.marginTop, safe.top + Space.m),
        math.max(side, safe.right),
        math.max(LibraryMetrics.marginBottom, safe.bottom),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: LibraryMetrics.sectionGap,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.xl,
            runSpacing: Space.m,
            children: [
              _title(AppType.screenTitle),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: LibraryMetrics.headerGap,
                runSpacing: Space.s,
                children: [
                  _SearchField(
                    controller: _search,
                    width: isWide
                        ? LibraryMetrics.searchWidth
                        : LibraryMetrics.searchWidthMedium,
                    onChanged: (text) => setState(() => _query = text),
                  ),
                  if (!isWide) ...[
                    WordButton(
                      'filter',
                      onPressed: _chooseFilter,
                      minHeight: Targets.action,
                      isUnderlined: _filter != ShelfFilter.all,
                    ),
                    WordButton(
                      'notes',
                      onPressed: null,
                      minHeight: Targets.action,
                    ),
                  ],
                  WordButton(
                    'import',
                    onPressed: null,
                    minHeight: Targets.action,
                  ),
                ],
              ),
            ],
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isWide) ...[
                  SizedBox(
                    width: LibraryMetrics.filterWidth,
                    child: Semantics(
                      container: true,
                      explicitChildNodes: true,
                      label: 'Library filters',
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FilterWords(
                              topics: topicsOf(widget.books),
                              current: _filter,
                              onChosen: _setFilter,
                            ),
                            const SizedBox(
                              height: LibraryMetrics.filterGroupGap,
                            ),
                            WordButton(
                              'notes',
                              onPressed: null,
                              minHeight: Targets.listWord,
                              style: AppType.body,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: gap),
                ],
                Expanded(
                  child: _list(
                    visible,
                    isPhone: false,
                    selected: selected,
                    onSelected: (book) => setState(() => _selected = book),
                  ),
                ),
                if (selected != null) ...[
                  SizedBox(width: gap),
                  SizedBox(
                    width: LibraryMetrics.detailWidth,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(left: BorderSide(color: colors.line)),
                      ),
                      child: BookDetails(
                        // Start each book at the top of its details.
                        key: ObjectKey(selected),
                        book: selected,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(countOf(visible.length, 'book'), style: hint),
              Text(widget.syncStatus, style: hint),
            ],
          ),
        ],
      ),
    );
  }

  Widget _phone(BuildContext context) {
    final colors = AppColors.of(context);
    final safe = MediaQuery.paddingOf(context);
    final isAll = _filter == ShelfFilter.all;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        math.max(Space.l, safe.left),
        math.max(LibraryMetrics.phoneTop, safe.top + Space.s),
        math.max(Space.l, safe.right),
        math.max(LibraryMetrics.phoneBottom, safe.bottom),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.m,
            children: [
              _title(AppType.screenTitlePhone),
              WordButton('import', onPressed: null, minHeight: Targets.action),
            ],
          ),
          const SizedBox(height: Space.l),
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: colors.line)),
              ),
              child: _list(_visible, isPhone: true),
            ),
          ),
          Semantics(
            container: true,
            explicitChildNodes: true,
            label: 'Main',
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: Space.m,
              children: [
                WordButton(
                  'all books',
                  onPressed: _showAll,
                  minHeight: Targets.action,
                  color: isAll ? colors.ink : colors.inkSoft,
                  isUnderlined: isAll,
                  isSelected: isAll,
                ),
                WordButton(
                  'filter',
                  onPressed: _chooseFilter,
                  minHeight: Targets.action,
                  color: isAll ? colors.inkSoft : colors.ink,
                  isUnderlined: !isAll,
                  isSelected: !isAll,
                ),
                WordButton(
                  'search',
                  onPressed: null,
                  minHeight: Targets.action,
                  color: colors.inkSoft,
                ),
                WordButton(
                  'notes',
                  onPressed: null,
                  minHeight: Targets.action,
                  color: colors.inkSoft,
                  alignment: Alignment.centerRight,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _title(TextStyle style) => Semantics(
    header: true,
    label: libraryHeading,
    excludeSemantics: true,
    // Half the letter spacing falls before the first letter. Take it back, so
    // the heading lines up with the text below.
    child: Transform.translate(
      offset: Offset(-style.letterSpacing! / 2, 0),
      child: Text(
        libraryHeading.toUpperCase(),
        style: style.copyWith(color: AppColors.of(context).ink),
      ),
    ),
  );

  Widget _list(
    List<Book> visible, {
    required bool isPhone,
    Book? selected,
    ValueChanged<Book>? onSelected,
  }) {
    if (widget.books.isEmpty) {
      return const EmptyLibrary(
        sentence: 'Nothing here yet.',
        action: 'import',
        onPressed: null,
      );
    }
    if (visible.isEmpty) {
      return EmptyLibrary(
        sentence: 'No book matches.',
        action: 'show all',
        onPressed: _showAll,
      );
    }
    return BookList(
      books: visible,
      isPhone: isPhone,
      selected: selected,
      onSelected: onSelected,
    );
  }
}

class _SearchField extends StatefulWidget {
  const _SearchField({
    required this.controller,
    required this.width,
    required this.onChanged,
  });

  final TextEditingController controller;
  final double width;
  final ValueChanged<String> onChanged;

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final verticalPadding =
        (Targets.action - AppType.body.fontSize! * AppType.body.height!) / 2;
    return ListenableBuilder(
      listenable: _focus,
      builder: (context, field) => Container(
        width: widget.width,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: _focus.hasFocus ? colors.accent : colors.lineStrong,
            ),
          ),
        ),
        child: field,
      ),
      child: TextField(
        controller: widget.controller,
        focusNode: _focus,
        onChanged: widget.onChanged,
        style: AppType.body.copyWith(color: colors.ink),
        decoration: InputDecoration(
          border: InputBorder.none,
          isDense: true,
          // Fills the height, so all of it can be tapped.
          contentPadding: EdgeInsets.symmetric(vertical: verticalPadding),
          hintText: 'search books and notes',
          hintStyle: AppType.bodyItalic.copyWith(color: colors.inkFaint),
        ),
      ),
    );
  }
}
