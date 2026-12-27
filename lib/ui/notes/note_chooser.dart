import 'package:material_ui/material_ui.dart';

import '../../data/zettel_repository.dart';
import '../../design/tokens.dart';
import '../../features/zettels/notes_controller.dart';
import '../widgets/line_field.dart';
import '../widgets/sheets.dart';
import '../widgets/word_button.dart';

/// A note that was chosen, or a new one to make when it has no id. The title
/// of a new note may be empty, but that of a new theme never is.
typedef ChosenNote = ({String? id, String title, bool isTheme});

/// Asks which note to link to. Null when the user changed their mind.
Future<ChosenNote?> chooseNote(
  BuildContext context,
  NotesController notes, {
  Set<String> except = const {},
  bool offersThemes = true,
  String label = 'Link to a note',
}) => showWordDialog(
  context,
  label: label,
  builder: (_) => _NoteChooser(
    notes,
    except: except,
    onlyThemes: false,
    offersThemes: offersThemes,
  ),
);

/// The same, among the themes only.
Future<ChosenNote?> chooseTheme(
  BuildContext context,
  NotesController notes, {
  Set<String> except = const {},
}) => showWordDialog(
  context,
  label: 'Choose a theme',
  builder: (_) => _NoteChooser(notes, except: except, onlyThemes: true),
);

class _NoteChooser extends StatefulWidget {
  const _NoteChooser(
    this.notes, {
    required this.except,
    required this.onlyThemes,
    this.offersThemes = true,
  });

  final NotesController notes;
  final Set<String> except;
  final bool onlyThemes;

  /// Whether what gathers others is offered too: themes and projects.
  final bool offersThemes;

  @override
  State<_NoteChooser> createState() => _NoteChooserState();
}

class _NoteChooserState extends State<_NoteChooser> {
  final _query = TextEditingController();

  static const _most = 50;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _choose(ChosenNote note) => Navigator.of(context).pop(note);

  void _chooseEntry(ZettelEntry note) =>
      _choose((id: note.id, title: note.title, isTheme: note.isTheme));

  String get _typed => _query.text.trim();

  bool _isOffered(ZettelEntry note) =>
      !widget.except.contains(note.id) &&
      (note.isTheme
          ? widget.offersThemes
          : !widget.onlyThemes && (widget.offersThemes || !note.isProject));

  /// By title first, and then by what the notes say.
  List<ZettelEntry> _find() {
    final byTitle = widget.notes
        .suggest(_typed, most: widget.notes.all.length)
        .where(_isOffered)
        .take(_most)
        .toList();
    final known = {for (final note in byTitle) note.id};
    return [
      ...byTitle,
      if (_typed.isNotEmpty)
        for (final note
            in widget.notes.search(_typed).where(_isOffered).take(_most))
          if (!known.contains(note.id)) note,
    ];
  }

  void _makeNew({bool isTheme = false}) =>
      _choose((id: null, title: _typed, isTheme: isTheme));

  void _submit() {
    final first = _typed.isEmpty ? null : _find().firstOrNull;
    if (first != null) return _chooseEntry(first);
    if (!widget.onlyThemes) return _makeNew();
    if (_typed.isNotEmpty) _makeNew(isTheme: true);
  }

  @override
  Widget build(BuildContext context) {
    final typed = _typed;
    final onlyThemes = widget.onlyThemes;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (onlyThemes || widget.notes.all.isNotEmpty)
          LineField(
            controller: _query,
            hint: onlyThemes && !widget.notes.all.any(_isOffered)
                ? 'name a new theme'
                : 'find a ${onlyThemes ? 'theme' : 'note'}, or name a new one',
            autofocus: true,
            onChanged: (_) => setState(() {}),
            onSubmitted: _submit,
          ),
        const SizedBox(height: Space.m),
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxHeight: NoteMetrics.chooserHeight,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                if (!onlyThemes)
                  WordButton(
                    typed.isEmpty ? 'new note' : 'new note “$typed”',
                    onPressed: _makeNew,
                    minHeight: Targets.listWord,
                    style: AppType.bodyItalic,
                  ),
                if (typed.isNotEmpty && widget.offersThemes)
                  WordButton(
                    'new theme “$typed”',
                    onPressed: () => _makeNew(isTheme: true),
                    minHeight: Targets.listWord,
                    style: AppType.bodyItalic,
                  ),
                for (final note in _find()) _entry(context, note),
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.m),
        WordButton(
          'close',
          onPressed: Navigator.of(context).pop,
          minHeight: Targets.action,
        ),
      ],
    );
  }

  Widget _entry(BuildContext context, ZettelEntry note) {
    final name = WordButton(
      note.name,
      onPressed: () => _chooseEntry(note),
      minHeight: Targets.listWord,
      style: AppType.body,
    );
    if (widget.onlyThemes || !note.isTheme && !note.isProject) return name;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: Space.m,
      children: [
        Expanded(child: name),
        Text(
          note.isTheme ? 'theme' : 'project',
          style: AppType.hint.copyWith(color: AppColors.of(context).inkFaint),
        ),
      ],
    );
  }
}
