import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/zettel_repository.dart';
import '../../design/tokens.dart';
import '../../features/zettels/notes_controller.dart';
import '../widgets/word_button.dart';
import 'note_page.dart';

/// A note beside an open book, and the notes the user follows from it. Give it
/// a new key to start with another note.
class NoteBeside extends StatefulWidget {
  const NoteBeside({
    super.key,
    required this.notes,
    required this.id,
    required this.onOpenPassage,
    required this.onOpenAddress,
    required this.onClose,
  });

  final NotesController notes;
  final String id;

  /// Shows a passage, which the note [noteId] cites.
  final void Function(CitedPassage passage, String noteId) onOpenPassage;
  final ValueChanged<Uri> onOpenAddress;
  final VoidCallback onClose;

  @override
  State<NoteBeside> createState() => _NoteBesideState();
}

class _NoteBesideState extends State<NoteBeside> {
  /// The current note last. Empty for a moment after the only one is deleted.
  late final _path = [widget.id];
  String? _deleted;
  Timer? _rest;

  @override
  void dispose() {
    _rest?.cancel();
    super.dispose();
  }

  void _open(String id) => setState(() => _path.add(id));

  void _onDeleted() {
    final id = _path.last;
    setState(() {
      _path.removeWhere((open) => open == id);
      _deleted = id;
    });
    _rest?.cancel();
    _rest = Timer(Motion.undoRest, () {
      widget.notes.forgetDeleted();
      setState(() => _deleted = null);
      if (_path.isEmpty) widget.onClose();
    });
  }

  void _undo() {
    final id = _deleted;
    widget.notes.undoDelete();
    if (id == null || widget.notes.entry(id) == null) return;
    _rest?.cancel();
    setState(() {
      _deleted = null;
      _path.add(id);
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.notes,
    builder: (context, _) {
      final colors = AppColors.of(context);
      Widget word(String word, VoidCallback onPressed) => WordButton(
        word,
        onPressed: onPressed,
        minHeight: Targets.action,
        color: colors.inkSoft,
      );
      final id = _path.lastOrNull;
      return Semantics(
        container: true,
        explicitChildNodes: true,
        label: 'Linked note',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: id == null
                  ? const SizedBox()
                  : SingleChildScrollView(
                      key: ValueKey((id, _path.length)),
                      padding: const EdgeInsets.only(
                        top: Space.m,
                        bottom: Space.l,
                      ),
                      child: NotePage(
                        notes: widget.notes,
                        id: id,
                        onOpenNote: _open,
                        onOpenPassage: (passage) =>
                            widget.onOpenPassage(passage, id),
                        onOpenAddress: widget.onOpenAddress,
                        onDeleted: _onDeleted,
                      ),
                    ),
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: LibraryMetrics.actionGap,
              children: [
                word('close note', widget.onClose),
                if (_path.length > 1)
                  word('back', () => setState(_path.removeLast)),
                if (_deleted != null && widget.notes.deleted != null) ...[
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      'Note deleted.',
                      style: AppType.hint.copyWith(color: colors.inkSoft),
                    ),
                  ),
                  word('undo', _undo),
                ],
              ],
            ),
          ],
        ),
      );
    },
  );
}
