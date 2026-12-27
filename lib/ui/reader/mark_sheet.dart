import 'package:material_ui/material_ui.dart';

import '../../data/annotation.dart';
import '../../design/tokens.dart';
import '../notes/note_markdown.dart';
import '../widgets/word_button.dart';
import 'mark_words.dart';
import 'note_editor.dart';

/// The pressed highlight at the bottom of a phone, with its note.
class MarkSheet extends StatefulWidget {
  const MarkSheet({
    super.key,
    required this.mark,
    required this.isEditing,
    required this.onEdit,
    required this.onChanged,
    required this.onDone,
    required this.dotsFor,
    required this.onDelete,
    required this.onDeleteNote,
    required this.onNotepad,
    required this.onLink,
    this.citing = const [],
    required this.onOpenNote,
    this.pages = const {},
    required this.onOpenAddress,
  });

  final Annotation mark;
  final bool isEditing;
  final VoidCallback onEdit;
  final bool Function(String note) onChanged;
  final VoidCallback onDone;

  /// The colours to choose from. They call back when one was chosen.
  final Widget? Function(VoidCallback onChosen) dotsFor;
  final VoidCallback onDelete;

  /// Deletes only what was written on it.
  final VoidCallback onDeleteNote;

  /// Opens the page for longer thoughts on it.
  final VoidCallback onNotepad;
  final VoidCallback onLink;
  final List<({String id, String title})> citing;
  final ValueChanged<String> onOpenNote;
  final ValueChanged<Uri> onOpenAddress;

  /// Where the marks of an e-book are.
  final Map<String, int?> pages;

  @override
  State<MarkSheet> createState() => _MarkSheetState();
}

class _MarkSheetState extends State<MarkSheet> {
  bool _isColoring = false;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final mark = widget.mark;
    Widget word(String word, VoidCallback onPressed) =>
        WordButton(word, onPressed: onPressed, minHeight: Targets.action);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Highlight',
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height / 2,
        ),
        decoration: BoxDecoration(
          color: colors.paper,
          border: Border(top: BorderSide(color: colors.lineStrong)),
        ),
        padding: const EdgeInsets.fromLTRB(
          ReaderMetrics.sheetPadding,
          Space.l,
          ReaderMetrics.sheetPadding,
          LibraryMetrics.phoneBottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: ReaderMetrics.sheetGap,
          children: [
            Text(
              placeLabel(mark, widget.pages),
              style: AppType.hint.copyWith(color: colors.inkFaint),
            ),
            if (widget.isEditing)
              Flexible(
                child: SingleChildScrollView(
                  reverse: true,
                  child: NoteEditor(
                    key: ValueKey(mark.id),
                    note: mark.note ?? '',
                    onChanged: widget.onChanged,
                    onDone: widget.onDone,
                  ),
                ),
              )
            else ...[
              if (mark.note case final note?) ...[
                Flexible(
                  child: SingleChildScrollView(
                    child: NoteMarkdown(
                      body: note,
                      style: AppType.body,
                      onOpenAddress: widget.onOpenAddress,
                    ),
                  ),
                ),
                if (hasNoteOnIt(mark))
                  Align(
                    alignment: Alignment.centerLeft,
                    child: word('delete note', widget.onDeleteNote),
                  ),
              ],
              if (widget.citing.isNotEmpty)
                CitingWords(notes: widget.citing, onOpened: widget.onOpenNote),
              Container(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: colors.line)),
                ),
                padding: const EdgeInsets.only(top: Space.s),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (_isColoring) ...[
                      ?widget.dotsFor(
                        () => setState(() => _isColoring = false),
                      ),
                      word('back', () => setState(() => _isColoring = false)),
                    ] else ...[
                      word(mark.note == null ? 'note' : 'edit', widget.onEdit),
                      word('notepad', widget.onNotepad),
                      word('link', widget.onLink),
                      if (mark.kind != AnnotationKind.note)
                        word(
                          'colour',
                          () => setState(() => _isColoring = true),
                        ),
                      word('delete', widget.onDelete),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
