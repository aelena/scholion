import 'package:material_ui/material_ui.dart';

import '../../data/book.dart';
import '../../data/note_text.dart';
import '../../design/tokens.dart';
import '../../features/library/sort_key.dart';
import '../../features/zettels/notes_controller.dart';
import '../widgets/line_field.dart';
import '../widgets/pressable.dart';
import '../widgets/sheets.dart';
import '../widgets/word_button.dart';

/// Makes a project with the name the user gives it, and returns its id. A name
/// that is taken leads to the project that has it. Null when the user changed
/// their mind.
Future<String?> askNewProject(BuildContext context, NotesController notes) =>
    showWordDialog(
      context,
      label: 'New project',
      builder: (_) => _NewProject(notes),
    );

class _NewProject extends StatefulWidget {
  const _NewProject(this.notes);

  final NotesController notes;

  @override
  State<_NewProject> createState() => _NewProjectState();
}

class _NewProjectState extends State<_NewProject> {
  final _name = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _create() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      return setState(() => _error = 'A project needs a name.');
    }
    final id =
        widget.notes.projects
            .where((it) => it.title.toLowerCase() == name.toLowerCase())
            .firstOrNull
            ?.id ??
        widget.notes.addProject(name)?.id;
    if (id == null) return setState(() => _error = _notSaved);
    Navigator.of(context).pop(id);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      LineField(
        controller: _name,
        label: 'name of the project',
        error: _error,
        autofocus: true,
        onSubmitted: _create,
      ),
      const SizedBox(height: Space.l),
      Wrap(
        spacing: LibraryMetrics.actionGap,
        children: [
          WordButton(
            'create',
            onPressed: _create,
            minHeight: Targets.action,
            isUnderlined: true,
          ),
          WordButton(
            'cancel',
            onPressed: Navigator.of(context).pop,
            minHeight: Targets.action,
          ),
        ],
      ),
    ],
  );
}

const _notSaved = 'This could not be saved. The device may be full.';

/// Asks which projects [book] is in. Each press is kept at once.
Future<void> chooseProjectsOf(
  BuildContext context,
  NotesController notes,
  Book book,
) => showWordDialog(
  context,
  label: 'Projects',
  builder: (_) => _Chooser(
    notes: notes,
    heading: book.title,
    hint: notes.projects.isEmpty
        ? 'name a new project'
        : 'find a project, or name a new one',
    choices: () => [
      for (final project in notes.projects)
        _Choice(
          id: project.id,
          name: project.title.isEmpty ? untitled : project.title,
          isChosen: project.books.contains(book.id),
        ),
    ],
    onPressed: (choice) =>
        notes.setInProject(choice.id, book.id, isIn: !choice.isChosen),
    onNew: (title) => notes.addProject(title, bookId: book.id) != null,
  ),
);

/// Asks which of [books] the project holds. Each press is kept at once.
Future<void> chooseBooksOf(
  BuildContext context,
  NotesController notes, {
  required String projectId,
  required List<Book> books,
}) {
  Set<String> chosen() => {
    for (final project in notes.projects)
      if (project.id == projectId) ...project.books,
  };
  // Those it has come first, and stay where they are when they are pressed.
  final before = chosen();
  final sorted = [
    ...books.where((book) => before.contains(book.id)),
    ...books.where((book) => !before.contains(book.id)),
  ];
  return showWordDialog(
    context,
    label: 'Choose books',
    builder: (_) => _Chooser(
      notes: notes,
      heading: notes.entry(projectId)?.name ?? untitled,
      hint: 'find a book',
      choices: () {
        final now = chosen();
        return [
          for (final book in sorted)
            _Choice(
              id: book.id,
              name: book.title,
              about: book.authorLine,
              isChosen: now.contains(book.id),
            ),
        ];
      },
      onPressed: (choice) =>
          notes.setInProject(projectId, choice.id, isIn: !choice.isChosen),
    ),
  );
}

class _Choice {
  _Choice({
    required this.id,
    required this.name,
    required this.isChosen,
    this.about = '',
  });

  final String id;
  final String name;
  final String about;
  final bool isChosen;

  late final _words = sortKey('$name $about').split(RegExp(r'[\s\-–—’/(]+'));

  /// Whether each of [wanted] starts one of its words.
  bool matches(List<String> wanted) =>
      wanted.every((word) => _words.any((own) => own.startsWith(word)));
}

class _Chooser extends StatefulWidget {
  const _Chooser({
    required this.notes,
    required this.heading,
    required this.hint,
    required this.choices,
    required this.onPressed,
    this.onNew,
  });

  final NotesController notes;
  final String heading;
  final String hint;
  final List<_Choice> Function() choices;
  final ValueChanged<_Choice> onPressed;

  /// Makes a new choice with this name. False when that failed.
  final bool Function(String name)? onNew;

  @override
  State<_Chooser> createState() => _ChooserState();
}

class _ChooserState extends State<_Chooser> {
  final _query = TextEditingController();
  late var _choices = widget.choices();

  /// What was typed led to a choice, so it is no name of a new one.
  bool _hasFound = false;

  @override
  void initState() {
    super.initState();
    widget.notes.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.notes.removeListener(_onChanged);
    _query.dispose();
    super.dispose();
  }

  void _onChanged() => setState(() => _choices = widget.choices());

  String get _typed => _query.text.trim();

  List<_Choice> _find() {
    if (_typed.isEmpty) return _choices;
    final wanted = sortKey(_typed).split(RegExp(r'\s+'));
    return [
      for (final choice in _choices)
        if (choice.matches(wanted)) choice,
    ];
  }

  bool get _isNew =>
      widget.onNew != null &&
      _typed.isNotEmpty &&
      !_choices.any((it) => it.name.toLowerCase() == _typed.toLowerCase());

  void _makeNew() {
    if (widget.onNew!(_typed)) setState(_query.clear);
  }

  void _done() {
    // A name that was typed but not entered is not lost.
    if (_isNew && !_hasFound && !widget.onNew!(_typed)) return;
    Navigator.of(context).pop();
  }

  void _submit() {
    if (_typed.isEmpty) return;
    if (_isNew) return _makeNew();
    final first = _find().firstOrNull;
    // Enter only ever adds, so a second press takes nothing out.
    if (first != null && !first.isChosen) widget.onPressed(first);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final found = _find();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            widget.heading,
            style: AppType.bodyItalic.copyWith(color: colors.inkSoft),
          ),
        ),
        const SizedBox(height: Space.m),
        LineField(
          controller: _query,
          hint: widget.hint,
          autofocus: true,
          onChanged: (_) => setState(() => _hasFound = false),
          onSubmitted: _submit,
        ),
        const SizedBox(height: Space.m),
        if (_isNew)
          WordButton(
            'new project “$_typed”',
            onPressed: _makeNew,
            minHeight: Targets.listWord,
            style: AppType.bodyItalic,
          ),
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxHeight: NoteMetrics.chooserHeight,
            ),
            child: ListView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: found.length,
              itemBuilder: (context, index) => _row(context, found[index]),
            ),
          ),
        ),
        const SizedBox(height: Space.m),
        if (widget.notes.hasFailed)
          Semantics(
            liveRegion: true,
            child: Text(
              _notSaved,
              style: AppType.hint.copyWith(color: colors.accent),
            ),
          ),
        WordButton('done', onPressed: _done, minHeight: Targets.action),
      ],
    );
  }

  Widget _row(BuildContext context, _Choice choice) {
    final colors = AppColors.of(context);
    final hint = AppType.hint.copyWith(color: colors.inkFaint);
    return Pressable(
      onPressed: () {
        _hasFound = true;
        widget.onPressed(choice);
      },
      isSelected: choice.isChosen,
      builder: (context, isHovered) => Container(
        constraints: BoxConstraints(minHeight: Targets.listWord),
        alignment: Alignment.centerLeft,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          spacing: Space.m,
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: choice.name,
                  children: [
                    if (choice.about.isNotEmpty)
                      TextSpan(text: '  ${choice.about}', style: hint),
                  ],
                ),
                style: AppType.body.copyWith(
                  color: isHovered
                      ? colors.accent
                      : choice.isChosen
                      ? colors.ink
                      : colors.inkSoft,
                ),
              ),
            ),
            if (choice.isChosen) Text('added', style: hint),
          ],
        ),
      ),
    );
  }
}
