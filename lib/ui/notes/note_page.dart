import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/book.dart';
import '../../data/note_text.dart';
import '../../data/zettel.dart';
import '../../data/zettel_repository.dart';
import '../../design/tokens.dart';
import '../../features/library/library_words.dart';
import '../../features/zettels/notes_controller.dart';
import '../widgets/keeper.dart';
import '../widgets/line_field.dart';
import '../widgets/pressable.dart';
import '../widgets/sheets.dart';
import '../widgets/word_button.dart';
import 'note_chooser.dart';
import 'note_markdown.dart';
import 'note_writer.dart';

/// One note: its title and text, the passages it cites, and the notes it is
/// linked with. Give each note its own key.
class NotePage extends StatefulWidget {
  const NotePage({
    super.key,
    required this.notes,
    required this.id,
    required this.onOpenNote,
    required this.onOpenPassage,
    required this.onOpenAddress,
    required this.onDeleted,
    this.onCreated,
    this.bookWith,
    this.onOpenBook,
    this.onChooseBooks,
    this.isNarrow = false,
    this.startsWriting = false,
    this.passageWord,
  });

  final NotesController notes;

  /// Null for a new note, which exists once something is written.
  final String? id;
  final ValueChanged<String> onOpenNote;
  final ValueChanged<CitedPassage> onOpenPassage;
  final ValueChanged<Uri> onOpenAddress;
  final VoidCallback onDeleted;
  final ValueChanged<String>? onCreated;

  /// The book with an id, or null when it is not known here. Without it, the
  /// books of a project are left out.
  final Book? Function(String id)? bookWith;
  final ValueChanged<Book>? onOpenBook;

  /// Asks which books the project with this id holds.
  final ValueChanged<String>? onChooseBooks;

  /// Draws the title smaller.
  final bool isNarrow;

  /// Goes on writing at the end of the text at once.
  final bool startsWriting;

  /// Says beside a passage what pressing it does. Null beside the open book.
  final String? passageWord;

  @override
  State<NotePage> createState() => _NotePageState();
}

class _NotePageState extends State<NotePage> {
  late String? _id = widget.id;
  late Zettel? _note = _read();
  late final _title = TextEditingController(text: _note?.title);
  late final _titleKeeper = Keeper(_title, _keepTitle);
  final _titleFocus = FocusNode();
  final _textFocus = FocusNode();

  /// A note without words waits for them. A theme needs none.
  late bool _isWriting = switch (_note) {
    null => true,
    final note =>
      widget.startsWriting ||
          note.body.isEmpty && !note.isTheme && !note.isProject,
  };
  LinkNames? _names;
  int? _caret;
  bool _startsLink = false;

  NotesController get _notes => widget.notes;
  Zettel? _read() => switch (_id) {
    final id? => _notes.byId(id),
    null => null,
  };

  @override
  void initState() {
    super.initState();
    _titleKeeper;
    if (_isWriting) (_note == null ? _titleFocus : _textFocus).requestFocus();
    _notes.addListener(_onChanged);
  }

  @override
  void dispose() {
    _notes.removeListener(_onChanged);
    _titleKeeper.dispose();
    _title.dispose();
    _titleFocus.dispose();
    _textFocus.dispose();
    super.dispose();
  }

  void _onChanged() => setState(() => _note = _read());

  bool _keepTitle(String text) =>
      _keep(title: text.replaceAll(RegExp(r'\s+'), ' ').trim());

  bool _keep({String? title, String? body}) {
    if (_id case final id?) return _notes.edit(id, title: title, body: body);
    if ((title ?? '').isEmpty && (body ?? '').trim().isEmpty) return true;
    final added = _notes.add(title: title ?? '', body: body ?? '');
    if (added == null) return false;
    _id = added.id;
    widget.onCreated?.call(added.id);
    if (mounted) _onChanged();
    return true;
  }

  void _write([int? place]) => setState(() {
    _startsLink = false;
    // Autofocus would leave it with whatever has it on this screen.
    _textFocus.requestFocus();
    if (_isWriting) return;
    final body = _note?.body ?? '';
    _names = _notes.names(except: _id);
    // Links are longer or shorter while they are written.
    _caret = place == null
        ? null
        : _names!.toEditor(body.substring(0, _outside(body, place))).length;
    _isWriting = true;
  });

  /// [place], or the end of the link it is in.
  static int _outside(String body, int place) {
    for (final link in noteLinkPattern.allMatches(body)) {
      if (link.start < place && place < link.end) return link.end;
    }
    return place;
  }

  void _linkNote() {
    _write();
    setState(() => _startsLink = true);
  }

  void _endWriting() => setState(() => _isWriting = false);

  /// Opens the note with this title, which is made if there is none yet.
  void _openName(String name) {
    final note = _note;
    if (note == null) return;
    final names = _notes.names(except: note.id);
    final id = names.idOf(name) ?? _notes.add(title: name.trim())?.id;
    if (id == null) return;
    _notes.edit(note.id, body: names.toStored(note.body));
    widget.onOpenNote(id);
  }

  /// Asks for the note that comes after this one, and opens it.
  Future<void> _continue() async {
    _titleKeeper.now();
    final id = _id;
    if (id == null) return;
    final chosen = await chooseNote(
      context,
      _notes,
      label: 'Continue with a note',
      except: {id, ..._notes.shelves.before(id)},
      offersThemes: false,
    );
    if (chosen == null || !mounted) return;
    final next = _notes.continueWith(id, next: chosen.id, title: chosen.title);
    if (next != null) widget.onOpenNote(next);
  }

  void _delete() {
    _titleKeeper.now();
    final id = _id;
    if (id != null && _notes.delete(id) != null) widget.onDeleted();
  }

  Future<void> _editTags() async {
    final tags = await askTags(context, _note?.tags ?? const []);
    final id = _id;
    if (tags != null && id != null) _notes.edit(id, tags: tags);
  }

  Future<void> _chooseRelation(LinkedNote link) async {
    final chosen = await askRelation(context, link);
    final id = _id;
    if (chosen != null && id != null) _notes.relate(id, link.id, chosen);
  }

  @override
  Widget build(BuildContext context) {
    final id = _id;
    final note = _note;
    final cited = id == null ? const <CitedPassage>[] : _notes.cited(id);
    final links = id == null ? const <LinkedNote>[] : _notes.linkedFrom(id);
    final backlinks = id == null ? const <LinkedNote>[] : _notes.linkingTo(id);
    final (:previous, :next) = id == null
        ? (previous: null, next: null)
        : _notes.shelves.around(id);
    final books = [
      if (widget.bookWith case final bookWith?)
        for (final id in note?.books ?? const <String>[]) ?bookWith(id),
    ];
    final onChooseBooks = note != null && note.isProject
        ? widget.onChooseBooks
        : null;
    return PopScope(
      // Before another screen asks what is new.
      onPopInvokedWithResult: (_, _) => _titleKeeper.now(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: NoteMetrics.gap,
        children: [
          _titleField(context),
          if (note != null && note.tags.isNotEmpty)
            Text(
              note.tags.join(', '),
              style: AppType.hint.copyWith(
                color: AppColors.of(context).inkFaint,
              ),
            ),
          if (_isWriting)
            NoteWriter(
              text: (_names ??= _notes.names(
                except: id,
              )).toEditor(note?.body ?? ''),
              names: _names!,
              caret: _caret,
              focusNode: _textFocus,
              startsLink: _startsLink,
              minLines: widget.isNarrow
                  ? NoteMetrics.emptyLines
                  : NoteMetrics.notepadLines,
              suggest: (query) => _notes.suggest(query, except: _id),
              hasTitle: _notes.hasTitle,
              onNewNote: (title) => _notes.add(title: title)?.id,
              onChanged: (text) => _keep(body: _names!.toStored(text)),
              onDone: _endWriting,
            )
          else
            _text(context, note?.body ?? ''),
          if (books.isNotEmpty)
            _section(context, 'books', [
              for (final book in books) _book(context, book),
            ]),
          if (cited.isNotEmpty)
            _section(context, 'from the margin', [
              for (final passage in cited) _passage(context, passage),
            ]),
          if (previous != null || next != null)
            _section(context, 'in sequence', [
              if (previous != null) _step(context, previous, 'previous'),
              if (next != null) _step(context, next, 'next'),
            ]),
          if (links.isNotEmpty)
            _section(context, 'linked notes', [
              for (final link in links)
                _link(context, link, onRelation: () => _chooseRelation(link)),
            ]),
          if (backlinks.isNotEmpty)
            _section(context, 'linked from', [
              for (final link in backlinks) _link(context, link),
            ]),
          if (note != null)
            Wrap(
              spacing: LibraryMetrics.actionGap,
              children: [
                if (!_isWriting)
                  _word(
                    context,
                    note.body.trim().isEmpty ? 'write' : 'edit',
                    _write,
                  ),
                if (!_isWriting) _word(context, 'link a note', _linkNote),
                if (_isWriting) _word(context, 'done', _endWriting),
                if (!note.isTheme && !note.isProject)
                  _word(context, 'continue', _continue),
                if (onChooseBooks != null)
                  _word(context, 'choose books', () => onChooseBooks(id!)),
                _word(context, 'tags', _editTags),
                _word(context, 'delete note', _delete),
              ],
            ),
        ],
      ),
    );
  }

  Widget _word(BuildContext context, String word, VoidCallback onPressed) =>
      WordButton(
        word,
        onPressed: onPressed,
        minHeight: Targets.action,
        color: AppColors.of(context).inkSoft,
      );

  Widget _titleField(BuildContext context) {
    final colors = AppColors.of(context);
    final style = widget.isNarrow ? AppType.detailTitle : AppType.noteTitle;
    return Semantics(
      label: 'Title',
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () {
            _titleKeeper.now();
            _titleFocus.unfocus();
          },
        },
        child: TextField(
          controller: _title,
          focusNode: _titleFocus,
          maxLines: null,
          // Enter goes on to the text, so a title stays one line long.
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => _titleKeeper.typed(),
          onSubmitted: (_) {
            _titleKeeper.now();
            _write();
          },
          onTapOutside: (_) {},
          style: style.copyWith(color: colors.ink),
          decoration: InputDecoration(
            border: InputBorder.none,
            isCollapsed: true,
            hintText: 'title',
            hintStyle: style.copyWith(color: colors.inkFaint),
          ),
        ),
      ),
    );
  }

  Widget _text(BuildContext context, String body) {
    if (body.trim().isEmpty) {
      return Pressable(
        onPressed: _write,
        builder: (context, isHovered) => Text(
          'write your own thoughts here',
          style: AppType.noteBody.copyWith(
            fontStyle: FontStyle.italic,
            color: isHovered
                ? AppColors.of(context).accent
                : AppColors.of(context).inkFaint,
          ),
        ),
      );
    }
    return NoteMarkdown(
      body: body,
      titleOf: (id) => _notes.entry(id)?.title,
      onOpenNote: widget.onOpenNote,
      onOpenName: _openName,
      onOpenAddress: widget.onOpenAddress,
      onPressed: _write,
    );
  }

  Widget _section(BuildContext context, String heading, List<Widget> rows) {
    final colors = AppColors.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.line)),
      ),
      padding: const EdgeInsets.only(top: NoteMetrics.sectionPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: NoteMetrics.sectionGap,
        children: [
          Semantics(
            header: true,
            child: Text(
              heading,
              style: AppType.hint.copyWith(color: colors.inkFaint),
            ),
          ),
          ...rows,
        ],
      ),
    );
  }

  Widget _passage(BuildContext context, CitedPassage passage) {
    final colors = AppColors.of(context);
    final row = Pressable(
      onPressed: () => widget.onOpenPassage(passage),
      builder: (context, isHovered) => Container(
        constraints: BoxConstraints(minHeight: Targets.listWord),
        alignment: Alignment.centerLeft,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          spacing: Space.l,
          children: [
            Expanded(
              child: Text(
                // Ink has no words to show.
                passage.text.isEmpty ? 'pen note' : passage.text,
                maxLines: ReaderMetrics.quoteLines,
                overflow: TextOverflow.ellipsis,
                style: AppType.bodyItalic.copyWith(
                  color: isHovered ? colors.accent : colors.ink,
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  passage.placeLabel,
                  style: AppType.mono.copyWith(color: colors.inkFaint),
                ),
                if (widget.passageWord case final word?)
                  Text(
                    word,
                    style: AppType.action.copyWith(
                      color: isHovered ? colors.accent : colors.inkSoft,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    final note = passage.note;
    if (note == null) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        Padding(
          padding: const EdgeInsets.only(left: NoteMetrics.indent),
          child: NoteMarkdown(
            body: note,
            style: AppType.body,
            onOpenAddress: widget.onOpenAddress,
          ),
        ),
      ],
    );
  }

  Widget _step(BuildContext context, ZettelEntry note, String word) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    spacing: Space.l,
    children: [
      Expanded(
        child: WordButton(
          note.name,
          onPressed: () => widget.onOpenNote(note.id),
          minHeight: Targets.listWord,
          style: AppType.body,
        ),
      ),
      Text(
        word,
        style: AppType.hint.copyWith(color: AppColors.of(context).inkFaint),
      ),
    ],
  );

  Widget _book(BuildContext context, Book book) {
    final onOpen = widget.onOpenBook;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: Space.l,
      children: [
        Expanded(
          child: WordButton(
            book.title,
            onPressed: onOpen == null ? null : () => onOpen(book),
            minHeight: Targets.listWord,
            style: AppType.body,
          ),
        ),
        if (book.markCount > 0)
          Text(
            book.marksLabel,
            style: AppType.hint.copyWith(color: AppColors.of(context).inkFaint),
          ),
      ],
    );
  }

  Widget _link(
    BuildContext context,
    LinkedNote link, {
    VoidCallback? onRelation,
  }) {
    final faint = AppColors.of(context).inkFaint;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: Space.l,
      children: [
        Expanded(
          child: WordButton(
            link.title.isEmpty ? untitled : link.title,
            onPressed: () => widget.onOpenNote(link.id),
            minHeight: Targets.listWord,
            style: AppType.body,
          ),
        ),
        if (onRelation == null)
          Text(link.relation.label, style: AppType.hint.copyWith(color: faint))
        else
          Semantics(
            hint: 'Change how they are linked',
            child: WordButton(
              link.relation.label,
              onPressed: onRelation,
              minHeight: Targets.listWord,
              style: AppType.hint,
              color: faint,
              alignment: Alignment.centerRight,
            ),
          ),
      ],
    );
  }
}

extension PassageWords on CitedPassage {
  /// `Bacon, 204`
  String get placeLabel => [
    authors.isEmpty ? bookTitle : authors.first.split(' ').last,
    if (page != null) '$page',
  ].join(', ');
}

/// Asks how a note stands to the one it links to.
Future<LinkRelation?> askRelation(BuildContext context, LinkedNote link) =>
    showWordDialog(
      context,
      label: 'How they are linked',
      builder: (context) {
        final hint = AppType.hint.copyWith(
          color: AppColors.of(context).inkFaint,
        );
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('this note', style: hint),
              const SizedBox(height: Space.s),
              for (final relation in LinkRelation.values)
                WordButton(
                  relation.verb,
                  onPressed: () => Navigator.of(context).pop(relation),
                  minHeight: Targets.listWord,
                  style: AppType.body,
                  isUnderlined: relation == link.relation,
                  isSelected: relation == link.relation,
                ),
              const SizedBox(height: Space.s),
              Text(link.title.isEmpty ? untitled : link.title, style: hint),
              const SizedBox(height: Space.l),
              WordButton(
                'close',
                onPressed: Navigator.of(context).pop,
                minHeight: Targets.action,
              ),
            ],
          ),
        );
      },
    );

/// Asks for the tags of a note. Null when nothing is to change.
Future<List<String>?> askTags(BuildContext context, List<String> tags) =>
    showWordDialog(context, label: 'Tags', builder: (_) => _TagEditor(tags));

class _TagEditor extends StatefulWidget {
  const _TagEditor(this.tags);

  final List<String> tags;

  @override
  State<_TagEditor> createState() => _TagEditorState();
}

class _TagEditorState extends State<_TagEditor> {
  late final _text = TextEditingController(text: widget.tags.join(', '));

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() => Navigator.of(context).pop(
    {
      for (final tag in _text.text.split(','))
        if (tag.trim().isNotEmpty) tag.trim(),
    }.toList(),
  );

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LineField(
        controller: _text,
        label: 'tags, separated by commas',
        autofocus: true,
        onSubmitted: _save,
      ),
      const SizedBox(height: Space.l),
      Wrap(
        spacing: LibraryMetrics.actionGap,
        children: [
          WordButton('save', onPressed: _save, minHeight: Targets.action),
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
