import 'package:material_ui/material_ui.dart';

import '../../data/zettel_repository.dart';
import '../../design/tokens.dart';
import '../../features/zettels/notes_controller.dart';
import '../widgets/line_field.dart';
import '../widgets/sheets.dart';
import '../widgets/word_button.dart';

/// A note to link a highlight to: one that exists, or a new one with a title,
/// which may be empty.
typedef ChosenNote = ({String? id, String title});

/// Asks which note a highlight belongs in.
Future<ChosenNote?> chooseNote(BuildContext context, NotesController notes) =>
    showWordDialog(
      context,
      label: 'Link to a note',
      builder: (_) => _NoteChooser(notes),
    );

class _NoteChooser extends StatefulWidget {
  const _NoteChooser(this.notes);

  final NotesController notes;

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

  String get _typed => _query.text.trim();

  /// By title first, and then by what the notes say.
  List<ZettelEntry> _find() {
    final byTitle = widget.notes.suggest(_typed, most: _most);
    final known = {for (final note in byTitle) note.id};
    return [
      ...byTitle,
      if (_typed.isNotEmpty)
        for (final note in widget.notes.search(_typed).take(_most))
          if (!known.contains(note.id)) note,
    ];
  }

  void _makeNew() => _choose((id: null, title: _typed));

  void _submit() {
    final first = _typed.isEmpty ? null : _find().firstOrNull;
    if (first == null) return _makeNew();
    _choose((id: first.id, title: first.title));
  }

  @override
  Widget build(BuildContext context) {
    final typed = _typed;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.notes.all.isNotEmpty)
          LineField(
            controller: _query,
            hint: 'find a note, or name a new one',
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
                WordButton(
                  typed.isEmpty ? 'new note' : 'new note “$typed”',
                  onPressed: _makeNew,
                  minHeight: Targets.listWord,
                  style: AppType.bodyItalic,
                ),
                for (final note in _find())
                  WordButton(
                    note.name,
                    onPressed: () => _choose((id: note.id, title: note.title)),
                    minHeight: Targets.listWord,
                    style: AppType.body,
                  ),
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
}
