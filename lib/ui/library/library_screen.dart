import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app_name.dart';
import '../../design/tokens.dart';
import '../../data/book.dart';
import '../../data/zettel.dart';
import '../../features/library/library_filter.dart';
import '../../features/library/library_words.dart';
import '../widgets/line_field.dart';
import '../widgets/sheets.dart';
import '../widgets/word_button.dart';
import 'book_details.dart';
import 'book_editor.dart';
import 'book_list.dart';
import 'filter_words.dart';

/// The library, in one of three layouts:
///
/// - wide: filters, list and details side by side, as in the approved screens;
/// - medium, such as an upright tablet: list and details, with the filters
///   behind a word;
/// - phone: the list alone, with a row of words at the bottom.
///
/// Books other than PDFs wait for Milestone 5. Until then their word is drawn
/// but announced as unavailable.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.books,
    required this.search,
    required this.onImport,
    required this.onSave,
    required this.onRead,
    required this.countNotes,
    required this.onNotes,
    required this.onMore,
    this.projects = const [],
    this.onNewProject,
    this.onOpenProject,
    this.onChooseBooks,
    this.notice,
    this.syncStatus = '',
  });

  /// In the order shown. Pass a new list when anything in it changed.
  final List<Book> books;

  /// The IDs of the books matching a query, or null when it asks for nothing.
  final Set<String>? Function(String query) search;
  final VoidCallback onImport;

  /// Keeps an edited book. Throws when that failed.
  final ValueChanged<Book> onSave;

  /// Opens a book, and returns it as it is once the reader is closed.
  final Future<Book> Function(Book book) onRead;

  /// How many of the user's own notes match a query.
  final int Function(String query) countNotes;

  /// Opens the notes that match a query, or all when it is empty.
  final ValueChanged<String> onNotes;

  /// Offers to export or delete a book, and returns it as it is afterwards.
  /// Null when it was deleted.
  final Future<Book?> Function(Book book) onMore;

  /// By name.
  final List<Project> projects;

  /// Asks for a new project and returns its id, or null when there is none.
  final Future<String?> Function()? onNewProject;

  /// Opens the page of the project with this id.
  final ValueChanged<String>? onOpenProject;

  /// Asks which books the project with this id holds.
  final ValueChanged<String>? onChooseBooks;

  /// A line about something under way, such as an import.
  final Widget? notice;
  final String syncStatus;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  LibraryFilter _filter = ShelfFilter.all;
  Set<String>? _matches;
  String? _selectedId;
  bool _isPhoneSearching = false;
  final _search = TextEditingController();
  late var _details = detailFiltersOf(widget.books);
  late var _projects = _projectFilters();

  List<ProjectFilter> _projectFilters() => [
    for (final project in widget.projects) ProjectFilter(project),
  ];

  @override
  void didUpdateWidget(LibraryScreen old) {
    super.didUpdateWidget(old);
    if (!identical(old.projects, widget.projects)) {
      _projects = _projectFilters();
      // The chosen one may hold other books now, or be gone.
      if (_filter is ProjectFilter) {
        _filter =
            _projects.where((it) => it == _filter).firstOrNull ??
            ShelfFilter.all;
      }
    }
    if (identical(old.books, widget.books)) return;
    _details = detailFiltersOf(widget.books);
    _matches = widget.search(_search.text);
    // An edit can remove the last book of the chosen filter.
    if (_filter case final DetailFilter filter
        when !widget.books.any(filter.matches)) {
      _filter = ShelfFilter.all;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Book> get _visible => [
    for (final book in widget.books)
      if (_filter.matches(book) && (_matches?.contains(book.id) ?? true)) book,
  ];

  void _find(String query) => setState(() => _matches = widget.search(query));

  void _togglePhoneSearch() => setState(() {
    _isPhoneSearching = !_isPhoneSearching;
    _search.clear();
    _matches = null;
  });

  List<String> _projectsOf(Book book) => [
    for (final project in _projects)
      if (project.matches(book)) project.label,
  ];

  Future<Book?> _edit(Book book) =>
      showBookEditor(context, book: book, onSave: widget.onSave);

  Future<Book> _read(Book book) async {
    if (!book.needsImport) return widget.onRead(book);
    widget.onImport();
    return book;
  }

  /// A phone has no room for details beside the list.
  Future<void> _openDetails(Book book) {
    var shown = book;
    return showPage(
      context,
      label: 'Selected book',
      builder: (_) => StatefulBuilder(
        builder: (context, setState) => BookDetails(
          book: shown,
          projects: _projectsOf(shown),
          isPhone: true,
          onRead: () async {
            final read = await _read(shown);
            if (context.mounted) setState(() => shown = read);
          },
          onEdit: () async {
            final edited = await _edit(shown);
            if (edited != null) setState(() => shown = edited);
          },
          onMore: () async {
            final kept = await widget.onMore(shown);
            if (!context.mounted) return;
            if (kept == null) return Navigator.of(context).pop();
            setState(() => shown = kept);
          },
        ),
      ),
    );
  }

  /// Shows the new project, and asks for its books at once.
  Future<void> _newProject() async {
    final id = await widget.onNewProject!();
    if (id == null || !mounted) return;
    _showAll();
    // Takes its name and books from [LibraryScreen.projects], which has it from
    // the next frame on.
    _setFilter(
      _projects.where((it) => it.id == id).firstOrNull ??
          ProjectFilter(Project(id: id, title: '')),
    );
    widget.onChooseBooks?.call(id);
  }

  void _setFilter(LibraryFilter filter) => setState(() => _filter = filter);

  void _showAll() => setState(() {
    _filter = ShelfFilter.all;
    _matches = null;
    _isPhoneSearching = false;
    _search.clear();
  });

  Future<void> _chooseFilter() async {
    final chosen = await showFilterSheet(
      context,
      projects: _projects,
      details: _details,
      current: _filter,
      onNewProject: widget.onNewProject == null ? null : _newProject,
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
    final selected =
        visible.where((book) => book.id == _selectedId).firstOrNull ??
        visible.firstOrNull;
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
                  SizedBox(
                    width: isWide
                        ? LibraryMetrics.searchWidth
                        : LibraryMetrics.searchWidthMedium,
                    child: _searchField(),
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
                      onPressed: () => widget.onNotes(''),
                      minHeight: Targets.action,
                    ),
                  ],
                  WordButton(
                    'import',
                    onPressed: widget.onImport,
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
                              projects: _projects,
                              details: _details,
                              current: _filter,
                              onChosen: _setFilter,
                              onNewProject: widget.onNewProject == null
                                  ? null
                                  : _newProject,
                            ),
                            const SizedBox(
                              height: LibraryMetrics.filterGroupGap,
                            ),
                            WordButton(
                              'notes',
                              onPressed: () => widget.onNotes(''),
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
                    namesProject: !isWide,
                    isPhone: false,
                    selected: selected,
                    onSelected: (book) => setState(() => _selectedId = book.id),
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
                        key: ValueKey(selected.id),
                        book: selected,
                        projects: _projectsOf(selected),
                        onRead: () => _read(selected),
                        onEdit: () => _edit(selected),
                        onMore: () => widget.onMore(selected),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.xl,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Space.m,
                children: [
                  Text(countOf(visible.length, 'book'), style: hint),
                  ?_foundNotes(),
                ],
              ),
              widget.notice ?? Text(widget.syncStatus, style: hint),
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
              WordButton(
                'import',
                onPressed: widget.onImport,
                minHeight: Targets.action,
              ),
            ],
          ),
          if (_isPhoneSearching) _searchField(autofocus: true),
          const SizedBox(height: Space.l),
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: colors.line)),
              ),
              child: _list(
                _visible,
                namesProject: true,
                isPhone: true,
                onSelected: _openDetails,
              ),
            ),
          ),
          ?_foundNotes(),
          ?widget.notice,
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
                  onPressed: _togglePhoneSearch,
                  minHeight: Targets.action,
                  color: _isPhoneSearching ? colors.ink : colors.inkSoft,
                  isUnderlined: _isPhoneSearching,
                  isSelected: _isPhoneSearching,
                ),
                WordButton(
                  'notes',
                  onPressed: () => widget.onNotes(''),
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

  /// The way to the notes that a search in the library also found.
  Widget? _foundNotes() {
    final query = _search.text;
    final count = _matches == null ? 0 : widget.countNotes(query);
    if (count == 0) return null;
    return WordButton(
      '${countOf(count, 'note')} found',
      onPressed: () => widget.onNotes(query),
      minHeight: Targets.listWord,
      style: AppType.hint,
      isUnderlined: true,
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

  Widget _searchField({bool autofocus = false}) => LineField(
    controller: _search,
    hint: 'search books and notes',
    onChanged: _find,
    autofocus: autofocus,
  );

  Widget _list(
    List<Book> visible, {
    required bool namesProject,
    required bool isPhone,
    Book? selected,
    ValueChanged<Book>? onSelected,
  }) {
    if (widget.books.isEmpty) {
      return EmptyLibrary(
        sentence: 'Nothing here yet.',
        action: 'import',
        onPressed: widget.onImport,
      );
    }
    final project = _filter;
    if (project is! ProjectFilter) {
      return _books(
        visible,
        isPhone: isPhone,
        selected: selected,
        onSelected: onSelected,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _projectLine(project, isNamed: namesProject),
        Expanded(
          child: _matches == null && !widget.books.any(project.matches)
              ? EmptyLibrary(
                  sentence: 'No books in this project yet.',
                  action: 'show all',
                  onPressed: _showAll,
                )
              : _books(
                  visible,
                  isPhone: isPhone,
                  selected: selected,
                  onSelected: onSelected,
                ),
        ),
      ],
    );
  }

  /// What can be done with the project whose books are shown. Its name is left
  /// out where the filters beside it say it already.
  Widget _projectLine(ProjectFilter project, {required bool isNamed}) {
    final colors = AppColors.of(context);
    Widget word(String word, ValueChanged<String>? onPressed) => WordButton(
      word,
      onPressed: onPressed == null ? null : () => onPressed(project.id),
      minHeight: Targets.action,
      color: colors.inkSoft,
    );
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.l,
      children: [
        if (isNamed)
          Padding(
            padding: const EdgeInsets.only(top: Space.s),
            child: Text(
              project.label,
              style: AppType.bodyItalic.copyWith(color: colors.ink),
            ),
          ),
        Wrap(
          spacing: LibraryMetrics.actionGap,
          children: [
            word('open page', widget.onOpenProject),
            word('choose books', widget.onChooseBooks),
          ],
        ),
      ],
    );
  }

  Widget _books(
    List<Book> visible, {
    required bool isPhone,
    Book? selected,
    ValueChanged<Book>? onSelected,
  }) {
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
