import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/annotation.dart';
import '../../data/book.dart';
import '../../data/book_text.dart';
import '../../data/ink.dart';
import '../../data/reading_position.dart';
import '../../data/zettel_repository.dart';
import '../../design/tokens.dart';
import '../../features/annotations/annotations_controller.dart';
import '../../features/reading/contents_entry.dart';
import '../../features/reading/handwriting.dart';
import '../../features/reading/reading_session.dart';
import '../../features/zettels/notes_controller.dart';
import '../notes/note_beside.dart';
import '../notes/note_chooser.dart';
import '../widgets/line_field.dart';
import '../widgets/sheets.dart';
import '../widgets/word_button.dart';
import 'ask_dialog.dart';
import 'contents_pane.dart';
import 'ebook/book_page.dart';
import 'ebook/ebook_reader_engine.dart';
import 'mark_sheet.dart';
import 'mark_words.dart';
import 'notes_pane.dart';
import 'pdf/pdf_reader_engine.dart';
import 'pen_tools.dart';
import 'reader_engine.dart';
import 'reader_scroll_bar.dart';
import 'text_panel.dart';

/// Opens an address in the system browser.
Future<void> openInBrowser(Uri address) async {
  try {
    await launchUrl(address, mode: LaunchMode.externalApplication);
  } on PlatformException {
    // Nothing on this device opens it.
  }
}

/// A passage to show in its book, and the note that led there.
typedef PassageInBook = ({CitedPassage passage, String noteId});

/// A book, and nothing else until the user moves the mouse, taps or uses the
/// keyboard. Then the title, a few words and the progress appear, and fade
/// again after a rest.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({
    super.key,
    required this.session,
    this.onOpenNote,
    this.canOpen,
    this.noteId,
    this.backWord = 'library',
    this.onOpenAddress = openInBrowser,
    this.openPage = WebBookPage.new,
  });

  final ReadingSession session;
  final ValueChanged<Uri> onOpenAddress;

  /// Makes the page that shows an e-book.
  final BookPage Function() openPage;

  /// Opens a linked note where there is no room beside the page, and returns
  /// the passage the user went to from it, if any. One in another book closes
  /// this screen, which returns it in turn.
  final Future<PassageInBook?> Function(String id)? onOpenNote;

  /// Whether the book of a passage can be read on this device.
  final bool Function(CitedPassage passage)? canOpen;

  /// The linked note to start with beside the page, where there is room.
  final String? noteId;

  /// Where leaving goes.
  final String backWord;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

typedef _NoteOpened = ({GlobalKey key, String id, bool startsWriting});

class _ReaderScreenState extends State<ReaderScreen> {
  late ReaderEngine _engine;
  late final AppLifecycleListener _lifecycle;

  bool _isAwake = true;
  bool _hasContents = false;
  bool _hasNotes = false;
  bool _isPenOut = false;
  late Pen _pen = widget.session.pen;
  bool _isErasing = false;

  /// The words that change the text of an e-book are shown.
  bool _hasTextWords = false;

  /// The annotation whose note is being written.
  String? _editing;

  /// What was deleted last, while the line that says so is shown.
  Annotation? _deleted;

  /// Only what was written on it, not all of [_deleted].
  bool _isOnlyNoteDeleted = false;

  /// The notes that were made from it and that nothing holds any more.
  List<String> _leftOver = const [];

  /// The note that something was just linked to, while a line says so.
  ({String id, String name})? _linked;

  /// The linked note beside the page. Each opening has its own key, which also
  /// keeps the writing when the note moves over the page and back.
  late _NoteOpened? _beside = switch (widget.noteId) {
    final id? => (key: GlobalKey(), id: id, startsWriting: false),
    null => null,
  };

  /// Whether that note fills the window.
  bool _isNoteLarge = false;
  bool _isInNote = false;

  /// Whether this device reads handwriting.
  bool _canReadInk = false;

  /// What handwriting was read as, while a line says so. No words at all are
  /// null.
  ({String? words})? _inkRead;

  /// A passage was pressed whose book is not on this device.
  bool _isMissing = false;

  /// The notes that cite each highlight.
  late CitingNotes _citing;
  Timer? _deletedRest;
  bool _isPhone = false;
  bool _isFinding = false;
  bool _isBarHeld = false;
  bool _isOnWords = false;
  bool _hasWordFocus = false;
  int _passwordTries = 0;

  Timer? _rest;
  Timer? _saving;
  ReadingPosition? _saved;
  final _find = TextEditingController();
  final _findFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _openBook(widget.session.start);
    _marks.addListener(_onMarksChanged);
    _citing = _notes.citing(_marks.bookId);
    _notes.addListener(_onNotesChanged);
    // The window may be closed from here, without this screen being told.
    _lifecycle = AppLifecycleListener(onInactive: _save, onHide: _save);
    _wake();
    _askHandwriting();
  }

  AnnotationsController get _marks => widget.session.annotations;
  NotesController get _notes => widget.session.notes;

  /// Shows what the book was opened for, once its pages are there.
  void _goToFirst() {
    final session = widget.session;
    final engine = _engine;
    final mark = _marks.byId(session.annotationId);
    final isPdf = session.book.format == BookFormat.pdf;
    final page = isPdf ? session.page : null;
    final words = isPdf ? null : session.words;
    if (mark == null && page == null && words == null) return;
    if (mark == null && words != null) {
      // As if the user had looked for them, so that it is clear what is shown.
      _find.text = words;
      _isFinding = true;
    }
    void go() {
      if (engine.place.value == null) return;
      engine.place.removeListener(go);
      if (mark != null) {
        engine.goToMark(mark);
      } else if (page != null) {
        engine.goToPage(page);
      } else {
        engine.find(words!);
      }
    }

    engine.place.addListener(go);
  }

  void _onNotesChanged() =>
      setState(() => _citing = _notes.citing(_marks.bookId));

  @override
  void dispose() {
    _save();
    _marks.removeListener(_onMarksChanged);
    _notes.removeListener(_onNotesChanged);
    _rest?.cancel();
    _deletedRest?.cancel();
    _lifecycle.dispose();
    _engine.dispose();
    _find.dispose();
    _findFocus.dispose();
    super.dispose();
  }

  void _openBook(ReadingPosition? start) {
    _passwordTries = 0;
    _engine = switch (widget.session.book.format) {
      BookFormat.pdf =>
        PdfReaderEngine(
            file: widget.session.file,
            start: switch (start) {
              final PdfPosition start => start,
              _ => null,
            },
            askPassword: _askPassword,
            onOpenLink: _openAddress,
            onStroke: (page, stroke, start, end) =>
                _marks.addStroke(page, stroke, start: start, end: end),
            onErase: _marks.keepStrokes,
          )
          ..pen = _pen
          ..isErasing = _isErasing
          ..isPenOut = _isPenOut,
      BookFormat.epub ||
      BookFormat.mobi ||
      BookFormat.azw3 => EbookReaderEngine(
        file: widget.session.file,
        start: start,
        text: _text,
        onOpenLink: _openAddress,
        onKey: _onPageKey,
        onText: (text) {
          _text = text;
          _keepText(text);
        },
        page: widget.openPage(),
      ),
    };
    _engine.markPages.addListener(_onPlaced);
    _engine.place.addListener(_onMoved);
    _engine.target.addListener(_onTarget);
    _engine.showMarks(_marks.all);
    _goToFirst();
  }

  late BookText _text = widget.session.text;

  void _keepText(BookText text) {
    try {
      widget.session.onText?.call(text);
    } on Exception {
      // Such as a full disk. The book on the screen has the change anyway.
    }
  }

  void _onPlaced() => setState(() {});

  /// A key pressed in an e-book, whose page keeps them from the app.
  bool _onPageKey(KeyPress press) {
    for (final MapEntry(key: keys, value: act) in _shortcuts(
      isPhone: _isPhone,
    ).entries) {
      if (!press.matches(keys)) continue;
      act();
      return true;
    }
    return false;
  }

  Future<void> _askHandwriting() async {
    final languages = await Handwriting.languages();
    if (mounted) setState(() => _canReadInk = languages.isNotEmpty);
  }

  void _tryAgain() {
    final failed = _engine;
    setState(() => _openBook(widget.session.start));
    failed.dispose();
  }

  Future<String?> _askPassword() async =>
      mounted ? askPassword(context, isRetry: _passwordTries++ > 0) : null;

  /// Books are untrusted, so only addresses for a browser or a letter open.
  void _openAddress(Uri address) {
    final full = address.hasScheme
        ? address
        : Uri.tryParse('https://$address') ?? address;
    if (const {'http', 'https', 'mailto'}.contains(full.scheme)) {
      widget.onOpenAddress(full);
    }
  }

  // Keeping the place.

  void _onMoved() => _saving ??= Timer(Motion.saveRest, _save);

  void _save() {
    _saving?.cancel();
    _saving = null;
    final position = _engine.position;
    if (position == null || identical(position, _saved)) return;
    _saved = position;
    try {
      widget.session.onMoved(position);
    } on Exception {
      // Such as a full disk. Losing the place must not disturb the reading.
    }
  }

  // Waking and resting.

  void _wake() {
    if (!_isAwake) setState(() => _isAwake = true);
    _rest?.cancel();
    _rest = Timer(Motion.readerRest, _onRested);
  }

  void _onRested() {
    final isNeeded =
        _isFinding ||
        _hasTextWords ||
        _isBarHeld ||
        _isOnWords ||
        _hasWordFocus ||
        _engine.place.value == null ||
        MediaQuery.accessibleNavigationOf(context);
    if (isNeeded) return _wake();
    setState(() => _isAwake = false);
  }

  void _onTap() {
    if (_hasTextWords) return _toggleTextWords();
    if (_isAwake && !_isFinding) {
      _rest?.cancel();
      setState(() => _isAwake = false);
    } else {
      _wake();
    }
  }

  // Marking.

  void _onMarksChanged() {
    _engine.showMarks(_marks.all);
    setState(() {
      _deleted = null;
      _leftOver = const [];
      _linked = null;
      _inkRead = null;
      if (_marks.byId(_editing) == null) _editing = null;
    });
  }

  /// The keys that work depend on it.
  void _onTarget() => setState(() {
    // On a phone the note is written in the highlight's own sheet.
    if (_isPhone && _pressed?.id != _editing) _editing = null;
  });

  /// The annotation that is pressed.
  Annotation? get _pressed => switch (_engine.target.value) {
    PressedMark(:final id) => _marks.byId(id),
    _ => null,
  };

  /// Whether the note's editor is on the screen, which takes the keys.
  bool get _isWriting =>
      _editing != null && (_isPhone ? _pressed?.id == _editing : _hasNotes);

  List<Passage> get _selected => switch (_engine.target.value) {
    SelectedWords(:final passages) => passages,
    _ => const [],
  };

  void _toggleTextWords() {
    setState(() => _hasTextWords = !_hasTextWords);
    _wake();
  }

  void _togglePen() {
    if (!_engine.canDraw) return;
    if (_isErasing) _setErasing(false);
    setState(() => _isPenOut = !_isPenOut);
    _engine
      ..isPenOut = _isPenOut
      ..focus();
  }

  void _setErasing(bool value) {
    setState(() => _isErasing = value);
    _engine.isErasing = value;
  }

  void _setPen(Pen pen) {
    // Whoever chooses a colour wants to write.
    if (_isErasing) _setErasing(false);
    setState(() => _pen = pen);
    _engine.pen = pen;
    // While the slider moves, it changes with every frame.
    if (!_isBarHeld) widget.session.onPen?.call(pen);
  }

  /// The colour of all of its strokes, or null when they differ.
  static PenColor? _penColorOf(Annotation mark) {
    final ink = mark.ink;
    final strokes = ink == null ? null : decodeInk(ink);
    final colors = {...?strokes?.map((stroke) => stroke.penColor)};
    return colors.length == 1 ? colors.single : null;
  }

  /// The colours for the pressed mark. A bare note has none.
  Widget? _dotsFor(Annotation mark, {VoidCallback? onChosen}) =>
      switch (mark.kind) {
        AnnotationKind.highlight => ColorDots.marks(
          current: mark.color,
          onChosen: (color) {
            onChosen?.call();
            _color(color);
          },
        ),
        AnnotationKind.ink => ColorDots.pens(
          current: _penColorOf(mark),
          onChosen: (color) {
            onChosen?.call();
            _marks.setInkColor(mark.id, color);
          },
        ),
        _ => null,
      };

  void _color(HighlightColor color) {
    if (_pressed case final mark?) {
      if (mark.kind != AnnotationKind.highlight) return;
      _marks.setColor(mark.id, color);
    } else if (_marks.highlight(_selected, color).isNotEmpty) {
      _engine.clearTarget();
    }
  }

  /// Opens the note of what is pressed or selected, which is highlighted first.
  void _note() {
    if (_pressed case final mark?) return _edit(mark);
    final added = _marks.highlight(_selected, _marks.lastColor).firstOrNull;
    if (added == null) return;
    _engine.goToMark(added);
    _edit(added);
  }

  void _edit(Annotation mark) => setState(() {
    _editing = mark.id;
    if (!_isPhone) _openNotes();
  });

  void _endEdit() {
    _marks.endNote();
    setState(() => _editing = null);
    _engine.focus();
  }

  void _delete(Annotation mark) {
    if (!_marks.delete(mark.id)) return;
    _engine.focus();
    setState(() {
      _deleted = mark;
      _isOnlyNoteDeleted = false;
      _leftOver = _notes.leftOver(_marks.lastUncited);
    });
    _restNotice();
  }

  /// Deletes what was written on [mark], which itself stays.
  void _deleteNote(Annotation mark) {
    // A step of its own to undo, not the end of the writing.
    _marks.endNote();
    if (!_marks.setNote(mark.id, '')) return;
    _marks.endNote();
    _engine.focus();
    setState(() {
      _deleted = mark;
      _isOnlyNoteDeleted = true;
    });
    _restNotice();
  }

  void _restNotice() {
    _deletedRest?.cancel();
    _deletedRest = Timer(Motion.undoRest, () {
      setState(() {
        _deleted = null;
        _leftOver = const [];
        _linked = null;
        _inkRead = null;
        _isMissing = false;
      });
    });
  }

  /// Deletes the notes that only the deleted highlight held. Undoing brings
  /// all of it back.
  void _deleteLeftOver() {
    _marks.addToLastStep([for (final id in _leftOver) ?_notes.delete(id)]);
    _notes.forgetDeleted();
    setState(() => _leftOver = const []);
  }

  /// Puts what is pressed or selected into a linked note, which the user
  /// chooses. A selection is highlighted first.
  Future<void> _link() async {
    final target = _engine.target.value;
    final chosen = await chooseNote(context, _notes);
    // Rotating or closing may have changed what is there.
    if (chosen == null || !mounted) return _engine.focus();
    final id = _linkTo(chosen, _marksOf(target));
    if (id == null) return;
    // A new theme needs no words yet, so the user stays in the book.
    if (chosen.id == null && !chosen.isTheme && _canOpenNotes) {
      return _openNote(id);
    }
    _engine.focus();
    setState(
      () => _linked = (id: id, name: _notes.entry(id)?.name ?? chosen.title),
    );
    _restNotice();
  }

  /// What is pressed, or the words that are selected, highlighted first.
  List<Annotation> _marksOf(ReaderTarget? target) {
    switch (target) {
      case PressedMark(:final id):
        return [?_marks.byId(id)];
      case SelectedWords(:final passages):
        final marks = _marks.highlight(passages, _marks.lastColor);
        if (marks.isNotEmpty) _engine.clearTarget();
        return marks;
      case null:
        return const [];
    }
  }

  /// Puts [marks] into the note, which is made if it is new. A selection over
  /// two pages is two highlights, for the same note.
  String? _linkTo(ChosenNote note, List<Annotation> marks) {
    var id = note.id;
    for (final mark in marks) {
      if (id != null) {
        _notes.cite(id, mark);
      } else {
        id = _notes.addFrom(mark, title: note.title, isTheme: note.isTheme)?.id;
        if (id == null) return null;
      }
    }
    return marks.isEmpty ? null : id;
  }

  /// Opens the page for longer thoughts on what is pressed or selected.
  void _notepad([Annotation? pressed]) {
    final marks = pressed == null ? _marksOf(_engine.target.value) : [pressed];
    if (marks.isEmpty) return;
    final id =
        _notes.notepadOf(marks.first) ??
        _linkTo((id: null, title: '', isTheme: false), marks);
    if (id != null) _openNote(id, startsWriting: true);
  }

  bool get _canOpenNotes => _fitsNote || widget.onOpenNote != null;

  Future<void> _openNote(String id, {bool startsWriting = false}) async {
    if (_fitsNote) {
      return setState(() {
        _linked = null;
        _beside = (key: GlobalKey(), id: id, startsWriting: startsWriting);
        _hasContents = false;
        if (!_fitsNoteAndList) _closeNotes();
      });
    }
    setState(() => _linked = null);
    final next = await widget.onOpenNote?.call(id);
    if (!mounted) return;
    _engine.focus();
    if (next != null) _openPassage(next.passage, next.noteId);
  }

  void _closeNote() {
    setState(() {
      _beside = null;
      _isNoteLarge = false;
    });
    _engine.focus();
  }

  void _openPassage(CitedPassage passage, String noteId) {
    if (passage.bookId != _marks.bookId) {
      if (widget.canOpen?.call(passage) ?? true) {
        return Navigator.of(context).pop((passage: passage, noteId: noteId));
      }
      setState(() => _isMissing = true);
      return _restNotice();
    }
    if (_marks.byId(passage.annotationId) case final mark?) {
      setState(() => _isNoteLarge = false);
      _engine.goToMark(mark);
    }
  }

  void _show(List<Annotation> changed) {
    if (changed.firstOrNull case final mark?) {
      _engine.goToMark(mark, isPressed: false);
    }
  }

  /// Copies the words of handwriting, and shows what they were taken for.
  Future<void> _copyInk(Annotation mark) async {
    final page = _engine.inkPageAt(mark.pdfAnchor?.pageIndex ?? 0);
    final strokes = mark.ink == null ? null : decodeInk(mark.ink!);
    if (page == null || strokes == null) return;
    final words = await Handwriting.read(
      strokes,
      aspect: page.aspect,
      quarters: page.quarters,
    );
    if (words != null) await Clipboard.setData(ClipboardData(text: words));
    if (!mounted) return;
    _engine.clearTarget();
    setState(() {
      _deleted = null;
      _leftOver = const [];
      _inkRead = (words: words);
    });
    _restNotice();
  }

  Future<void> _copyMark(Annotation mark) async {
    await Clipboard.setData(ClipboardData(text: mark.text ?? ''));
    _engine.clearTarget();
  }

  Widget? _menuFor(BuildContext context, ReaderTarget target) {
    switch (target) {
      case SelectedWords(:final passages, :final canCopy):
        final canMark = passages.isNotEmpty;
        if (!canMark && !canCopy) return null;
        return MarkMenu(
          isPhone: _isPhone,
          dots: canMark ? ColorDots.marks(onChosen: _color) : null,
          words: [
            if (canMark) ...[
              (word: 'note', onPressed: _note),
              (word: 'notepad', onPressed: _notepad),
              (word: 'link', onPressed: _link),
            ],
            if (canCopy)
              (
                word: 'copy',
                onPressed: () async {
                  await _engine.copySelection();
                  _engine.clearTarget();
                },
              ),
          ],
        );
      case PressedMark(:final id):
        final mark = _marks.byId(id);
        // A phone shows it in a sheet instead.
        if (mark == null || _isPhone) return null;
        if (_isWriting && _editing == id) return null;
        return MarkMenu(
          dots: _dotsFor(mark),
          words: [
            (word: mark.note == null ? 'note' : 'edit', onPressed: _note),
            (word: 'notepad', onPressed: _notepad),
            (word: 'link', onPressed: _link),
            if (mark.text != null && _engine.canCopy)
              (word: 'copy', onPressed: () => _copyMark(mark)),
            if (mark.kind == AnnotationKind.ink && _canReadInk)
              (word: 'copy text', onPressed: () => _copyInk(mark)),
            if (hasNoteOnIt(mark))
              (word: 'delete note', onPressed: () => _deleteNote(mark)),
            (word: deleteWord(mark), onPressed: () => _delete(mark)),
          ],
        );
    }
  }

  // What the words do.

  /// Whether contents and notes fit beside the page together.
  bool _fitsBoth = true;

  /// Whether a linked note fits beside the page, and the list of notes too.
  bool _fitsNote = false;
  bool _fitsNoteAndList = false;

  void _openNotes() {
    _isNoteLarge = false;
    _hasNotes = true;
    if (!_fitsBoth) _hasContents = false;
    if (!_fitsNoteAndList) _beside = null;
  }

  void _closeNotes() {
    _hasNotes = false;
    if (_editing == null) return;
    // Its editor is kept as it goes, and hands the keys back to the page.
    _editing = null;
    _engine.focus();
  }

  Future<void> _toggleNotes({required bool isPhone}) async {
    if (!isPhone) {
      return setState(_hasNotes ? _closeNotes : _openNotes);
    }
    final chosen = await showPage<Annotation>(
      context,
      label: 'Notes',
      builder: (context) => ListenableBuilder(
        listenable: Listenable.merge([_marks, _engine.markPages]),
        builder: (context, _) => NotesPane(
          marks: _marks.all,
          current: null,
          editing: null,
          onChosen: Navigator.of(context).pop,
          onEdit: _edit,
          onChanged: _marks.setNote,
          onDone: _endEdit,
          onDelete: _delete,
          onDeleteNote: _deleteNote,
          onOpenAddress: _openAddress,
          citing: _citing,
          onOpenNote: _openNote,
          onNotepad: _notepad,
          inkPageAt: _engine.inkPageAt,
          pages: _engine.markPages.value,
        ),
      ),
    );
    if (chosen != null && mounted) _engine.goToMark(chosen);
  }

  Future<void> _toggleContents({required bool isPhone}) async {
    if (!isPhone) {
      return setState(() {
        _hasContents = !_hasContents;
        if (_hasContents) {
          _beside = null;
          _isNoteLarge = false;
        }
        if (_hasContents && !_fitsBoth) _closeNotes();
      });
    }
    final chosen = await showPage<ContentsEntry>(
      context,
      label: 'Contents',
      builder: (context) => ListenableBuilder(
        listenable: Listenable.merge([_engine.contents, _engine.currentEntry]),
        builder: (context, _) => ContentsPane(
          entries: _engine.contents.value,
          current: _engine.currentEntry.value,
          onChosen: Navigator.of(context).pop,
        ),
      ),
    );
    if (chosen != null && mounted) _engine.goToEntry(chosen);
  }

  void _startFinding() {
    setState(() => _isFinding = true);
    _wake();
    _find.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _find.text.length,
    );
    _findFocus.requestFocus();
  }

  void _stopFinding() {
    if (!_isFinding) return;
    _find.clear();
    _engine
      ..find('')
      ..focus();
    setState(() => _isFinding = false);
    _wake();
  }

  Future<void> _askPage() async {
    final count = _engine.place.value?.pageCount;
    if (count == null) return;
    final page = await askPage(context, pageCount: count);
    if (page != null && mounted) _engine.goToPage(page);
  }

  Map<ShortcutActivator, VoidCallback> _shortcuts({required bool isPhone}) {
    final isApple = switch (defaultTargetPlatform) {
      TargetPlatform.iOS || TargetPlatform.macOS => true,
      _ => false,
    };
    SingleActivator command(LogicalKeyboardKey key) =>
        SingleActivator(key, control: !isApple, meta: isApple);
    return {
      command(LogicalKeyboardKey.keyF): _startFinding,
      command(LogicalKeyboardKey.keyG): _askPage,
      command(LogicalKeyboardKey.keyT): () => _toggleContents(isPhone: isPhone),
      command(LogicalKeyboardKey.digit0): _engine.showFullWidth,
      const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true):
          _engine.goBack,
      command(LogicalKeyboardKey.keyP): _togglePen,
      command(LogicalKeyboardKey.keyM): () => _toggleNotes(isPhone: isPhone),
      if (_isFinding)
        const SingleActivator(LogicalKeyboardKey.escape): _stopFinding
      // While something is being written, keys belong to the text.
      else if (!_isWriting && !_isInNote) ...{
        command(LogicalKeyboardKey.keyZ): () => _show(_marks.undo()),
        command(LogicalKeyboardKey.keyY): () => _show(_marks.redo()),
        SingleActivator(
          LogicalKeyboardKey.keyZ,
          control: !isApple,
          meta: isApple,
          shift: true,
        ): () =>
            _show(_marks.redo()),
        if (_engine.target.value == null && _hasTextWords)
          const SingleActivator(LogicalKeyboardKey.escape): _toggleTextWords,
        if (_engine.target.value == null && _isPenOut)
          const SingleActivator(LogicalKeyboardKey.escape): _togglePen,
        if (_isPenOut)
          const SingleActivator(LogicalKeyboardKey.keyE): () =>
              _setErasing(!_isErasing),
        if (_engine.target.value != null) ...{
          const SingleActivator(LogicalKeyboardKey.escape): _engine.clearTarget,
          const SingleActivator(LogicalKeyboardKey.keyH): () =>
              _color(_marks.lastColor),
          for (final (index, color) in HighlightColor.values.indexed)
            SingleActivator(_digits[index]): () => _color(color),
          const SingleActivator(LogicalKeyboardKey.keyN): _note,
          const SingleActivator(LogicalKeyboardKey.keyL): _link,
        },
        if (_pressed case final mark?)
          const SingleActivator(LogicalKeyboardKey.delete): () => _delete(mark),
      },
    };
  }

  static const _digits = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
  ];

  @override
  Widget build(BuildContext context) => PopScope(
    // Before the library asks where the user is in the book.
    onPopInvokedWithResult: (_, _) => _save(),
    child: _layout(),
  );

  Widget _layout() => LayoutBuilder(
    builder: (context, constraints) {
      final scale = math.max(
        1,
        MediaQuery.textScalerOf(context).scale(AppType.body.fontSize!) /
            AppType.body.fontSize!,
      );
      final width = constraints.maxWidth / scale;
      final isPhone =
          width < LibraryMetrics.mediumFrom ||
          constraints.maxHeight < LibraryMetrics.minPaneHeight;
      _isPhone = isPhone;
      final side = isPhone
          ? Space.l
          : width >= LibraryMetrics.roomyFrom
          ? LibraryMetrics.marginRoomy
          : Space.xl;
      _fitsBoth =
          constraints.maxWidth >=
          ReaderMetrics.contentsWidth +
              ReaderMetrics.notesWidth +
              side +
              ReaderMetrics.minPageWidth;
      _fitsNote = !isPhone && width >= LibraryMetrics.wideFrom;
      _fitsNoteAndList =
          _fitsNote &&
          constraints.maxWidth >=
              NoteMetrics.besideWidth(constraints.maxWidth, side) +
                  ReaderMetrics.notesWidth +
                  side +
                  ReaderMetrics.minPageWidth;
      return CallbackShortcuts(
        bindings: _shortcuts(isPhone: isPhone),
        child: Scaffold(
          // The find field is at the top, clear of any keyboard.
          resizeToAvoidBottomInset: false,
          body: SafeArea(
            child: MouseRegion(
              onHover: (_) => _wake(),
              child: ValueListenableBuilder(
                valueListenable: _engine.problem,
                builder: (context, problem, _) => problem == null
                    ? _reader(context, isPhone: isPhone, side: side)
                    : _problem(context, problem, side: side),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _reader(
    BuildContext context, {
    required bool isPhone,
    required double side,
  }) {
    final colors = AppColors.of(context);
    final hasNotes = _hasNotes && !isPhone;
    final beside = _fitsNote ? _beside : null;
    final notesWidth = Space.l + ReaderMetrics.notesWidth + side - Space.m;
    return Stack(
      children: [
        Positioned.fill(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (beside != null)
                Container(
                  width: NoteMetrics.besideWidth(
                    MediaQuery.sizeOf(context).width,
                    side,
                  ),
                  decoration: BoxDecoration(
                    border: Border(right: BorderSide(color: colors.line)),
                  ),
                  padding: EdgeInsets.fromLTRB(
                    side,
                    ReaderMetrics.headerHeight,
                    Space.xl,
                    ReaderMetrics.footerHeight,
                  ),
                  child: _isNoteLarge ? null : _noteBeside(beside),
                ),
              if (_hasContents && !isPhone)
                SizedBox(
                  width: ReaderMetrics.contentsWidth,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(right: BorderSide(color: colors.line)),
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        // The titles line up with the word above them.
                        side - ReaderMetrics.contentsMark,
                        ReaderMetrics.headerHeight,
                        Space.xs,
                        ReaderMetrics.footerHeight,
                      ),
                      child: ListenableBuilder(
                        listenable: Listenable.merge([
                          _engine.contents,
                          _engine.currentEntry,
                        ]),
                        builder: (context, _) => ContentsPane(
                          entries: _engine.contents.value,
                          current: _engine.currentEntry.value,
                          onChosen: _engine.goToEntry,
                        ),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: KeyedSubtree(
                  key: ObjectKey(_engine),
                  child: _engine.buildView(
                    context,
                    onTap: _onTap,
                    menuFor: _menuFor,
                  ),
                ),
              ),
              if (hasNotes)
                SizedBox(
                  width: notesWidth,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      Space.l,
                      ReaderMetrics.headerHeight,
                      // Its text ends below the last word above.
                      side - Space.m,
                      ReaderMetrics.footerHeight,
                    ),
                    child: NotesPane(
                      marks: _marks.all,
                      current: _pressed?.id,
                      editing: _editing,
                      onChosen: _engine.goToMark,
                      onEdit: _edit,
                      onChanged: _marks.setNote,
                      onDone: _endEdit,
                      onDelete: _delete,
                      onDeleteNote: _deleteNote,
                      onOpenAddress: _openAddress,
                      citing: _citing,
                      onOpenNote: _openNote,
                      onNotepad: _notepad,
                      inkPageAt: _engine.inkPageAt,
                      pages: _engine.markPages.value,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Positioned(
          top: ReaderMetrics.headerHeight,
          bottom: ReaderMetrics.footerHeight,
          right: hasNotes ? notesWidth : 0,
          width: ReaderMetrics.contentsWidth / 2,
          child: _Fading(
            isShown: _isAwake,
            child: ReaderScrollBar(
              engine: _engine,
              onHeld: (isHeld) {
                _isBarHeld = isHeld;
                _wake();
              },
            ),
          ),
        ),
        if (beside != null && _isNoteLarge)
          Positioned.fill(
            child: Container(
              color: colors.paper,
              padding: EdgeInsets.fromLTRB(
                side,
                ReaderMetrics.headerHeight,
                side,
                ReaderMetrics.footerHeight,
              ),
              child: _noteBeside(beside),
            ),
          ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: _words(
            Container(
              constraints: BoxConstraints(
                minHeight: ReaderMetrics.headerHeight,
              ),
              padding: EdgeInsets.symmetric(
                horizontal: side,
                vertical: ReaderMetrics.headerPadding,
              ),
              alignment: Alignment.center,
              child: _isFinding
                  ? _findRow(context, isPhone: isPhone)
                  : _headerRow(context, isPhone: isPhone),
            ),
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: _words(
            Padding(
              padding: EdgeInsets.symmetric(horizontal: side),
              child: _footer(context, isPhone: isPhone),
            ),
          ),
        ),
        if (_engine.text case final text? when _hasTextWords)
          Positioned(
            left: isPhone ? 0 : null,
            right: isPhone ? 0 : side + (hasNotes ? notesWidth : 0),
            bottom: ReaderMetrics.footerHeight,
            child: ValueListenableBuilder(
              valueListenable: text,
              builder: (context, text, _) =>
                  TextPanel(text: text, onChanged: _engine.setText),
            ),
          ),
        if (_pressed case final mark? when isPhone)
          Positioned(
            left: 0,
            right: 0,
            // Above the on-screen keyboard.
            bottom: MediaQuery.viewInsetsOf(context).bottom,
            child: MarkSheet(
              key: ValueKey(mark.id),
              mark: mark,
              isEditing: _editing == mark.id,
              onEdit: () => _edit(mark),
              onChanged: (note) => _marks.setNote(mark.id, note),
              onDone: _endEdit,
              dotsFor: (onChosen) => _dotsFor(mark, onChosen: onChosen),
              onDelete: () => _delete(mark),
              onDeleteNote: () => _deleteNote(mark),
              onNotepad: _notepad,
              onLink: _link,
              onOpenAddress: _openAddress,
              citing: _citing[mark.id] ?? const [],
              pages: _engine.markPages.value,
              onOpenNote: _openNote,
            ),
          )
        else if (_notice(context) case final notice?)
          Positioned(
            left: Space.m,
            right: Space.m,
            bottom:
                (isPhone && _isPenOut
                    ? ReaderMetrics.penFooterPhone
                    : ReaderMetrics.footerHeight) +
                Space.m,
            child: Center(child: notice),
          ),
      ],
    );
  }

  Widget _noteBeside(_NoteOpened note) => Focus(
    key: note.key,
    canRequestFocus: false,
    skipTraversal: true,
    onFocusChange: (isIn) => setState(() => _isInNote = isIn),
    child: NoteBeside(
      notes: _notes,
      id: note.id,
      startsWriting: note.startsWriting,
      isLarge: _isNoteLarge,
      onResize: () => setState(() => _isNoteLarge = !_isNoteLarge),
      onOpenPassage: _openPassage,
      onOpenAddress: _openAddress,
      onClose: _closeNote,
    ),
  );

  /// One line about the last change, or null.
  Widget? _notice(BuildContext context) {
    final deleted = _deleted;
    final linked = _linked;
    final hasFailed = _marks.hasFailed || _notes.hasFailed;
    final inkRead = _inkRead;
    if (deleted == null &&
        linked == null &&
        inkRead == null &&
        !hasFailed &&
        !_isMissing) {
      return null;
    }
    final colors = AppColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.paper,
        border: Border.all(color: colors.lineStrong),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: ReaderMetrics.menuPaddingWide,
        vertical: ReaderMetrics.menuPaddingVertical,
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: ReaderMetrics.menuGap,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              hasFailed
                  ? 'This could not be saved. The disk may be full.'
                  : _isMissing
                  ? 'This book cannot be opened on this device yet.'
                  : inkRead != null
                  ? switch (inkRead.words) {
                      final words? => 'Copied “$words”.',
                      null => 'No words could be read.',
                    }
                  : deleted == null
                  ? 'Linked to “${linked!.name}”.'
                  : _isOnlyNoteDeleted
                  ? 'Note deleted.'
                  : switch (deleted.kind) {
                      AnnotationKind.highlight => 'Highlight deleted.',
                      AnnotationKind.note => 'Note deleted.',
                      AnnotationKind.ink => 'Ink deleted.',
                    },
              style: AppType.hint.copyWith(color: colors.inkSoft),
            ),
          ),
          if (deleted != null && !_isMissing)
            WordButton(
              'undo',
              onPressed: () => _show(_marks.undo()),
              minHeight: Targets.action,
            ),
          if (_leftOver.isNotEmpty)
            WordButton(
              'delete its note too',
              onPressed: _deleteLeftOver,
              minHeight: Targets.action,
            ),
          if (deleted == null && linked != null && !_isMissing && _canOpenNotes)
            WordButton(
              'open',
              onPressed: () => _openNote(linked.id),
              minHeight: Targets.action,
            ),
        ],
      ),
    );
  }

  /// A strip of words on paper, which stays while the mouse or the keyboard
  /// is on it.
  Widget _words(Widget child) => _Fading(
    isShown: _isAwake,
    child: MouseRegion(
      onEnter: (_) => _isOnWords = true,
      onExit: (_) => _isOnWords = false,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (hasFocus) {
          _hasWordFocus = hasFocus;
          _wake();
        },
        child: ColoredBox(color: AppColors.of(context).paper, child: child),
      ),
    ),
  );

  Widget _headerRow(BuildContext context, {required bool isPhone}) {
    final colors = AppColors.of(context);
    final book = widget.session.book;
    final hasContents = _hasContents && !isPhone;
    final hasNotes = _hasNotes && !isPhone;
    final title = Text(
      [book.title, if (book.authors.isNotEmpty) book.authorLine].join(', '),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: AppType.author.copyWith(color: colors.inkSoft),
    );
    return SizedBox(
      height: Targets.action,
      child: NavigationToolbar(
        middleSpacing: Space.m,
        leading: WordButton(
          widget.backWord,
          onPressed: Navigator.of(context).pop,
          minHeight: Targets.action,
          color: colors.inkSoft,
        ),
        middle: title,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: isPhone ? Space.m : LibraryMetrics.actionGap,
          children: [
            WordButton(
              'contents',
              onPressed: () => _toggleContents(isPhone: isPhone),
              minHeight: Targets.action,
              color: hasContents ? colors.ink : colors.inkSoft,
              isUnderlined: hasContents,
              isSelected: isPhone ? null : hasContents,
            ),
            WordButton(
              'find',
              onPressed: _startFinding,
              minHeight: Targets.action,
              alignment: Alignment.center,
              color: colors.inkSoft,
            ),
            WordButton(
              'notes',
              onPressed: () => _toggleNotes(isPhone: isPhone),
              minHeight: Targets.action,
              alignment: _engine.canDraw
                  ? Alignment.center
                  : Alignment.centerRight,
              color: hasNotes ? colors.ink : colors.inkSoft,
              isUnderlined: hasNotes,
              isSelected: isPhone ? null : hasNotes,
            ),
            if (_engine.canDraw)
              WordButton(
                'pen',
                onPressed: _togglePen,
                minHeight: Targets.action,
                alignment: Alignment.centerRight,
                color: _isPenOut ? colors.ink : colors.inkSoft,
                isUnderlined: _isPenOut,
                isSelected: _isPenOut,
              ),
          ],
        ),
      ),
    );
  }

  Widget _findRow(BuildContext context, {required bool isPhone}) {
    final colors = AppColors.of(context);
    final field = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, shift: true):
            _engine.findPrevious,
      },
      child: LineField(
        controller: _find,
        focusNode: _findFocus,
        hint: 'find in this book',
        autofocus: true,
        onChanged: _engine.find,
        onSubmitted: () {
          _engine.findNext();
          _findFocus.requestFocus();
        },
      ),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      spacing: Space.m,
      children: [
        if (isPhone)
          Expanded(child: field)
        else
          SizedBox(width: ReaderMetrics.findWidth, child: field),
        ValueListenableBuilder(
          valueListenable: _engine.findState,
          builder: (context, found, _) => Row(
            mainAxisSize: MainAxisSize.min,
            spacing: Space.m,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(switch (found) {
                  FindState(:final count, :final current?) =>
                    '$current / $count',
                  FindState(count: 0, isRunning: false)
                      when _find.text.trim().isNotEmpty =>
                    'none',
                  _ => '',
                }, style: AppType.mono.copyWith(color: colors.inkFaint)),
              ),
              if (found.count > 0) ...[
                WordButton(
                  isPhone ? 'back' : 'previous',
                  onPressed: _engine.findPrevious,
                  minHeight: Targets.action,
                ),
                WordButton(
                  'next',
                  onPressed: _engine.findNext,
                  minHeight: Targets.action,
                ),
              ],
            ],
          ),
        ),
        WordButton('close', onPressed: _stopFinding, minHeight: Targets.action),
      ],
    );
  }

  Widget _footer(BuildContext context, {required bool isPhone}) {
    final colors = AppColors.of(context);
    final mono = AppType.mono.copyWith(color: colors.inkFaint);
    Widget word(String word, VoidCallback onPressed) => WordButton(
      word,
      onPressed: onPressed,
      minHeight: Targets.action,
      color: colors.inkSoft,
    );
    final tools = PenTools(
      pen: _pen,
      onChanged: _setPen,
      onHeld: (isHeld) {
        _isBarHeld = isHeld;
        if (!isHeld) widget.session.onPen?.call(_pen);
        _wake();
      },
      isErasing: _isErasing,
      onErase: () => _setErasing(!_isErasing),
      isPhone: isPhone,
    );
    final isNarrow =
        MediaQuery.sizeOf(context).width < ReaderMetrics.penAndZoomWidth;
    return ListenableBuilder(
      listenable: Listenable.merge([_engine.place, _engine.backPage]),
      builder: (context, _) {
        final place = _engine.place.value;
        final back = _engine.backPage.value;
        final part = place == null ? 0.0 : place.page / place.pageCount;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: colors.line,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: part,
                  child: Container(
                    height: LibraryMetrics.hairline,
                    color: colors.ink,
                  ),
                ),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: ReaderMetrics.footerHeight - LibraryMetrics.hairline,
              ),
              child: place == null
                  ? null
                  // The pen needs all of the row on a phone.
                  : isPhone && _isPenOut
                  ? tools
                  : Row(
                      spacing: LibraryMetrics.actionGap,
                      children: [
                        Expanded(
                          child: Row(
                            spacing: LibraryMetrics.actionGap,
                            children: [
                              Semantics(
                                hint: 'Go to page',
                                child: WordButton(
                                  '${place.page} / ${place.pageCount}',
                                  onPressed: _askPage,
                                  minHeight: Targets.action,
                                  style: AppType.mono,
                                  color: colors.inkFaint,
                                ),
                              ),
                              if (back != null)
                                Flexible(
                                  child: word(
                                    'back to page $back',
                                    _engine.goBack,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (_isPenOut) tools,
                        // Fingers pinch instead, and beside the pen there is
                        // not always room.
                        if (!isPhone && !(_isPenOut && isNarrow)) ...[
                          word('smaller', _engine.zoomOut),
                          word('larger', _engine.zoomIn),
                          if (_engine.text == null)
                            place.isWholePage
                                ? word('full width', _engine.showFullWidth)
                                : word('whole page', _engine.showWholePage),
                        ],
                        if (_engine.text != null)
                          WordButton(
                            'text',
                            onPressed: _toggleTextWords,
                            minHeight: Targets.action,
                            color: _hasTextWords ? colors.ink : colors.inkSoft,
                            isUnderlined: _hasTextWords,
                            isSelected: _hasTextWords,
                          ),
                        Text('${(part * 100).round()}%', style: mono),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _problem(
    BuildContext context,
    ReaderProblem problem, {
    required double side,
  }) => Padding(
    padding: EdgeInsets.symmetric(horizontal: side, vertical: Space.xl),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.m,
      children: [
        Text(
          switch (problem) {
            ReaderProblem.needsPassword => 'This book needs its password.',
            ReaderProblem.unreadable =>
              'This book could not be opened. Its file may be damaged or gone.',
          },
          style: AppType.bodyItalic.copyWith(
            color: AppColors.of(context).inkSoft,
          ),
        ),
        WordButton(
          'try again',
          onPressed: _tryAgain,
          minHeight: Targets.action,
        ),
        WordButton(
          widget.backWord,
          onPressed: Navigator.of(context).pop,
          minHeight: Targets.action,
        ),
      ],
    ),
  );
}

/// Fades its child. While hidden it lets every touch through, but a keyboard
/// or a screen reader still finds it.
class _Fading extends StatelessWidget {
  const _Fading({required this.isShown, required this.child});

  final bool isShown;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !isShown,
    child: AnimatedOpacity(
      opacity: isShown ? 1 : 0,
      alwaysIncludeSemantics: true,
      duration: Motion.fadeOf(context),
      child: child,
    ),
  );
}
