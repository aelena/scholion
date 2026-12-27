import 'package:material_ui/material_ui.dart';

import '../../data/annotation.dart';
import '../../design/tokens.dart';
import '../notes/note_markdown.dart';
import '../widgets/pressable.dart';
import '../widgets/word_button.dart';
import 'ink_preview.dart';
import 'mark_words.dart';
import 'note_editor.dart';
import 'reader_engine.dart';

/// Everything marked in a book, in the order of its pages.
class NotesPane extends StatefulWidget {
  const NotesPane({
    super.key,
    required this.marks,
    required this.current,
    required this.editing,
    required this.onChosen,
    required this.onEdit,
    required this.onChanged,
    required this.onDone,
    required this.onDelete,
    required this.onDeleteNote,
    required this.onOpenAddress,
    this.citing = const {},
    this.onOpenNote,
    required this.onNotepad,
    this.pages = const {},
    required this.inkPageAt,
  });

  final List<Annotation> marks;

  /// The one that is pressed on the page.
  final String? current;

  /// The one whose note is being written.
  final String? editing;
  final ValueChanged<Annotation> onChosen;
  final ValueChanged<Annotation> onEdit;
  final bool Function(String id, String note) onChanged;
  final VoidCallback onDone;
  final ValueChanged<Annotation> onDelete;

  /// Deletes only what was written on it.
  final ValueChanged<Annotation> onDeleteNote;
  final ValueChanged<Uri> onOpenAddress;
  final CitingNotes citing;
  final ValueChanged<String>? onOpenNote;

  /// Opens the page for longer thoughts on it.
  final ValueChanged<Annotation> onNotepad;

  /// Where the marks of an e-book are.
  final Map<String, int?> pages;
  final InkPage? Function(int pageIndex) inkPageAt;

  @override
  State<NotesPane> createState() => _NotesPaneState();
}

class _NotesPaneState extends State<NotesPane> {
  final _scroll = ScrollController();
  final _currentRow = GlobalKey();

  String? get _shown => widget.editing ?? widget.current;

  @override
  void initState() {
    super.initState();
    _bringIntoView();
  }

  @override
  void didUpdateWidget(NotesPane old) {
    super.didUpdateWidget(old);
    if ((old.editing ?? old.current) != _shown) _bringIntoView();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _bringIntoView() =>
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted || !_scroll.hasClients) return;
        final index = widget.marks.indexWhere((mark) => mark.id == _shown);
        if (index < 0) return;
        // Entries differ in height, so those far away are found step by step.
        for (var i = 0; i < 5 && _currentRow.currentContext == null; i++) {
          final position = _scroll.position;
          _scroll.jumpTo(
            (position.maxScrollExtent * index / widget.marks.length).clamp(
              0,
              position.maxScrollExtent,
            ),
          );
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted) return;
        }
        for (final policy in [
          ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        ]) {
          final row = _currentRow.currentContext;
          if (row == null || !row.mounted) return;
          await Scrollable.ensureVisible(row, alignmentPolicy: policy);
        }
      });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (widget.marks.isEmpty) {
      return Align(
        alignment: Alignment.topLeft,
        child: Text(
          'Nothing marked yet. Select words to highlight them.',
          style: AppType.bodyItalic.copyWith(color: colors.inkSoft),
        ),
      );
    }
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Notes',
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: RawScrollbar(
          controller: _scroll,
          thumbColor: colors.lineStrong,
          thickness: ReaderMetrics.scrollBarWidth,
          minThumbLength: ReaderMetrics.scrollBarMinLength,
          interactive: true,
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.only(right: Space.m),
            itemCount: widget.marks.length,
            itemBuilder: (context, index) {
              final mark = widget.marks[index];
              return Padding(
                key: mark.id == _shown ? _currentRow : ValueKey(mark.id),
                padding: const EdgeInsets.only(bottom: ReaderMetrics.notesGap),
                child: _entry(context, mark),
              );
            },
          ),
        ),
      ),
    );
  }

  InkPage? _pageOf(Annotation mark) => switch (mark.pdfAnchor) {
    final anchor? => widget.inkPageAt(anchor.pageIndex),
    null => null,
  };

  Widget _entry(BuildContext context, Annotation mark) {
    final colors = AppColors.of(context);
    final isCurrent = mark.id == widget.current;
    final isEditing = mark.id == widget.editing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Pressable(
          onPressed: () => widget.onChosen(mark),
          isSelected: isCurrent,
          builder: (context, isHovered) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: ReaderMetrics.notesLineGap,
            children: [
              if (mark.text case final text?)
                Text(
                  '“$text”',
                  maxLines: ReaderMetrics.quoteLines,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodyItalic.copyWith(
                    color: isHovered
                        ? colors.accent
                        : isCurrent
                        ? colors.ink
                        : colors.inkSoft,
                  ),
                ),
              if ((mark.ink, _pageOf(mark)) case (final ink?, final page?))
                InkPreview(ink: ink, page: page),
              if (mark.note case final note? when !isEditing)
                NoteMarkdown(
                  body: note,
                  style: AppType.body,
                  onOpenAddress: widget.onOpenAddress,
                ),
              if (!isEditing)
                Text(
                  placeLabel(mark, widget.pages),
                  style: AppType.place.copyWith(color: colors.inkFaint),
                ),
            ],
          ),
        ),
        if (widget.citing[mark.id] case final notes?)
          CitingWords(
            notes: notes,
            onOpened: (id) => widget.onOpenNote?.call(id),
          ),
        if (isEditing)
          NoteEditor(
            key: ValueKey(mark.id),
            note: mark.note ?? '',
            onChanged: (note) => widget.onChanged(mark.id, note),
            onDone: widget.onDone,
          )
        else if (isCurrent)
          Wrap(
            spacing: LibraryMetrics.actionGap,
            children: [
              WordButton(
                mark.note == null ? 'note' : 'edit',
                onPressed: () => widget.onEdit(mark),
                minHeight: Targets.action,
              ),
              WordButton(
                'notepad',
                onPressed: () => widget.onNotepad(mark),
                minHeight: Targets.action,
              ),
              if (hasNoteOnIt(mark))
                WordButton(
                  'delete note',
                  onPressed: () => widget.onDeleteNote(mark),
                  minHeight: Targets.action,
                ),
              WordButton(
                deleteWord(mark),
                onPressed: () => widget.onDelete(mark),
                minHeight: Targets.action,
              ),
            ],
          ),
      ],
    );
  }
}
