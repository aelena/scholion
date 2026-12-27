import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/note_formatting.dart';
import '../../data/note_text.dart';
import '../../data/zettel_repository.dart';
import '../../design/tokens.dart';
import '../widgets/keeper.dart';
import '../widgets/pressable.dart';
import '../widgets/word_button.dart';
import 'live_markdown.dart';

/// The text of a note while it is being written. Typing `[[` offers the notes
/// it could link to.
class NoteWriter extends StatefulWidget {
  const NoteWriter({
    super.key,
    required this.text,
    required this.names,
    required this.suggest,
    required this.hasTitle,
    required this.onNewNote,
    required this.onChanged,
    required this.onDone,
    this.caret,
    required this.focusNode,
    this.minLines = NoteMetrics.emptyLines,
    this.startsLink = false,
  });

  /// With titles in its links, not ids.
  final String text;
  final LinkNames names;
  final List<ZettelEntry> Function(String query) suggest;
  final bool Function(String title) hasTitle;

  /// Makes a note with this title and returns its id, or null when that failed.
  final String? Function(String title) onNewNote;

  /// Keeps the text as it is now. False when that failed.
  final bool Function(String text) onChanged;
  final VoidCallback onDone;

  /// Where to go on writing. Null for the end.
  final int? caret;
  final FocusNode focusNode;

  /// How much room there is before anything is written.
  final int minLines;

  /// Offers the notes to link to at once.
  final bool startsLink;

  @override
  State<NoteWriter> createState() => _NoteWriterState();
}

/// One line of the list: a note, or null for a new one with the typed title.
typedef _Suggestion = ({ZettelEntry? note, String label});

class _NoteWriterState extends State<NoteWriter> {
  late final _text = LiveMarkdownController(widget.text)
    ..selection = TextSelection.collapsed(
      offset: (widget.caret ?? widget.text.length).clamp(0, widget.text.length),
    );
  late final _keeper = Keeper(_text, (text) => widget.onChanged(text));
  final _overlay = OverlayPortalController();
  final _field = GlobalKey();
  final _anchor = LayerLink();

  List<_Suggestion> _suggestions = const [];
  String? _query;
  int _chosen = 0;

  /// Closed with Escape. It stays closed until another link is begun.
  int? _dismissedAt;

  @override
  void initState() {
    super.initState();
    _keeper;
    _text.addListener(_look);
    if (widget.startsLink) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _linkNote();
      });
    }
  }

  @override
  void dispose() {
    _keeper.dispose();
    _text.dispose();
    super.dispose();
  }

  /// Offers notes while the caret is in a link that is not closed yet.
  void _look() {
    final selection = _text.selection;
    final open = selection.isValid && selection.isCollapsed
        ? openLinkAt(_text.text, selection.baseOffset)
        : null;
    if (open == null || open.start == _dismissedAt) {
      if (open == null) _dismissedAt = null;
      if (_suggestions.isNotEmpty) setState(() => _suggestions = const []);
      _query = null;
      _overlay.hide();
      return;
    }
    if (open.words == _query) return;
    _query = open.words;
    final typed = open.words.trim();
    setState(() {
      _chosen = 0;
      _suggestions = [
        for (final note in widget.suggest(open.words))
          (note: note, label: note.name),
        if (typed.isNotEmpty && !widget.hasTitle(typed))
          (note: null, label: 'new note “$typed”'),
        // The first note of all has nothing to offer yet.
        if (typed.isEmpty && widget.suggest('').isEmpty)
          (note: null, label: 'type the title of a new note'),
      ];
    });
    // The caret's place is known once the new letters are laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _suggestions.isEmpty) return;
      _overlay.show();
      setState(() {});
    });
  }

  bool get _isApple => switch (Theme.of(context).platform) {
    TargetPlatform.iOS || TargetPlatform.macOS => true,
    _ => false,
  };

  bool get _isOffering => _suggestions.isNotEmpty && _overlay.isShowing;

  void _move(int by) =>
      setState(() => _chosen = (_chosen + by) % _suggestions.length);

  void _dismiss() {
    _dismissedAt = openLinkAt(_text.text, _text.selection.baseOffset)?.start;
    _look();
  }

  void _choose(_Suggestion suggestion) {
    final caret = _text.selection.baseOffset;
    final open = openLinkAt(_text.text, caret);
    if (open == null) return;
    final String? id;
    final String title;
    if (suggestion.note case final note?) {
      (id, title) = (note.id, note.title);
    } else {
      title = open.words.trim();
      if (title.isEmpty) return;
      id = widget.onNewNote(title);
    }
    if (id == null) return;
    final after = _text.text.substring(caret);
    final link = '${widget.names.nameOf(id, title)}]]';
    _text.value = TextEditingValue(
      text:
          _text.text.substring(0, open.start) +
          link +
          (after.startsWith(']]') ? after.substring(2) : after),
      selection: TextSelection.collapsed(offset: open.start + link.length),
    );
    // A new link shows up in the lists below at once.
    _keeper.now();
  }

  void _done() {
    _keeper.now();
    widget.onDone();
  }

  /// Begins a link, for those who do not know `[[`. Selected words become what
  /// to look for.
  void _linkNote() => _format((text, start, end) {
    final needsSpace = start > 0 && text[start - 1].trim().isNotEmpty;
    final added = '${needsSpace ? ' ' : ''}[[${text.substring(start, end)}';
    final at = start + added.length;
    return (text: text.replaceRange(start, end, added), start: at, end: at);
  });

  void _around(String mark) =>
      _format((text, start, end) => toggleAround(text, start, end, mark));

  void _line(LineKind kind) =>
      _format((text, start, end) => toggleLines(text, start, end, kind));

  void _format(Edited Function(String text, int start, int end) edit) {
    _text.change(edit);
    _keeper.typed();
    widget.focusNode.requestFocus();
  }

  /// The words below the text, for those who do not know the marks.
  Widget _formats(AppColors colors) {
    Widget word(String word, VoidCallback onPressed) => WordButton(
      word,
      onPressed: onPressed,
      minHeight: Targets.action,
      style: AppType.hint,
      color: colors.inkSoft,
    );
    return TextFieldTapRegion(
      // The keys stay with the text.
      child: ExcludeFocus(
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          label: 'Format',
          child: Wrap(
            spacing: NoteMetrics.formatGap,
            children: [
              word('bold', () => _around('**')),
              word('italic', () => _around('*')),
              for (final kind in LineKind.values)
                word(kind.name, () => _line(kind)),
              word('link a note', _linkNote),
            ],
          ),
        ),
      ),
    );
  }

  Map<ShortcutActivator, VoidCallback> get _shortcuts => {
    for (final (key, mark) in const [
      (LogicalKeyboardKey.keyB, '**'),
      (LogicalKeyboardKey.keyI, '*'),
    ])
      SingleActivator(key, control: !_isApple, meta: _isApple): () =>
          _around(mark),
    if (_isOffering) ...{
      const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1),
      const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1),
      // While letters are being composed, Enter belongs to the keyboard.
      if (!_text.value.isComposingRangeValid) ...{
        const SingleActivator(LogicalKeyboardKey.enter): () =>
            _choose(_suggestions[_chosen]),
        const SingleActivator(LogicalKeyboardKey.tab): () =>
            _choose(_suggestions[_chosen]),
      },
      const SingleActivator(LogicalKeyboardKey.escape): _dismiss,
    } else
      const SingleActivator(LogicalKeyboardKey.escape): _done,
    const SingleActivator(LogicalKeyboardKey.enter, control: true): _done,
    const SingleActivator(LogicalKeyboardKey.enter, meta: true): _done,
  };

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return PopScope(
      // Before another screen asks what is new.
      onPopInvokedWithResult: (_, _) => _keeper.now(),
      child: CallbackShortcuts(
        bindings: _shortcuts,
        child: OverlayPortal(
          controller: _overlay,
          overlayChildBuilder: _offer,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CompositedTransformTarget(
                link: _anchor,
                child: Semantics(label: 'Text', child: _editor(colors)),
              ),
              // Below, so that the text stays where it was being read.
              _formats(colors),
            ],
          ),
        ),
      ),
    );
  }

  Widget _editor(AppColors colors) => TextField(
    key: _field,
    controller: _text,
    focusNode: widget.focusNode,
    minLines: widget.minLines,
    maxLines: null,
    keyboardType: TextInputType.multiline,
    textCapitalization: TextCapitalization.sentences,
    inputFormatters: [ContinueLines()],
    // Headings are higher than the other lines.
    strutStyle: StrutStyle.disabled,
    onChanged: (_) => _keeper.typed(),
    // A finger outside may only want to scroll.
    onTapOutside: (_) {},
    onTapUpOutside: (event) {
      if (event.kind != PointerDeviceKind.touch) _done();
    },
    style: AppType.noteBody.copyWith(color: colors.ink),
    decoration: InputDecoration(
      border: InputBorder.none,
      isCollapsed: true,
      hintText:
          'Your own thoughts. To link another note, press “link a note” '
          'below or type [[',
      hintMaxLines: NoteMetrics.emptyLines,
      hintStyle: AppType.noteBody.copyWith(
        color: colors.inkFaint,
        fontStyle: FontStyle.italic,
      ),
    ),
  );

  static EditableTextState? _editable(Element root) {
    EditableTextState? found;
    void visit(Element element) {
      if (found != null) return;
      if (element case StatefulElement(:final EditableTextState state)) {
        found = state;
      } else {
        element.visitChildren(visit);
      }
    }

    root.visitChildren(visit);
    return found;
  }

  /// The list, below the line of the caret, or above it near the bottom.
  Widget _offer(BuildContext context) {
    final field = _field.currentContext;
    if (field == null || _suggestions.isEmpty) return const SizedBox();
    final box = field.findRenderObject()! as RenderBox;
    final editable = _editable(field as Element)!.renderEditable;
    final caret = editable.getLocalRectForCaret(_text.selection.extent);
    final corner = editable.localToGlobal(caret.bottomLeft, ancestor: box);
    final screen = MediaQuery.sizeOf(context);
    final width = math.min(
      NoteMetrics.suggestionsWidth,
      screen.width - 2 * Space.m,
    );
    final height =
        _suggestions.length * NoteMetrics.suggestionTarget +
        2 * Space.s +
        2 * LibraryMetrics.hairline;
    final onScreen = box.localToGlobal(corner);
    final isBelow =
        onScreen.dy + height + Space.m <
            screen.height - MediaQuery.viewInsetsOf(context).bottom ||
        onScreen.dy - caret.height - height < Space.m;
    final left = onScreen.dx.clamp(
      Space.m,
      math.max(Space.m, screen.width - width - Space.m),
    );
    final colors = AppColors.of(context);
    return Positioned(
      left: 0,
      top: 0,
      width: width,
      child: CompositedTransformFollower(
        link: _anchor,
        followerAnchor: isBelow ? Alignment.topLeft : Alignment.bottomLeft,
        offset:
            corner +
            Offset(
              left - onScreen.dx,
              isBelow ? Space.xs : -caret.height - Space.xs,
            ),
        // Pressing it is not pressing outside the text.
        child: TextFieldTapRegion(
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            label: 'Notes to link to',
            child: Container(
              decoration: BoxDecoration(
                color: colors.paper,
                border: Border.all(color: colors.lineStrong),
              ),
              padding: const EdgeInsets.symmetric(
                vertical: Space.s,
                horizontal: NoteMetrics.suggestionsPadding,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, suggestion) in _suggestions.indexed)
                    _row(colors, suggestion, isChosen: index == _chosen),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(
    AppColors colors,
    _Suggestion suggestion, {
    required bool isChosen,
  }) => ExcludeFocus(
    // The keys stay with the text.
    child: Pressable(
      onPressed: () => _choose(suggestion),
      isSelected: isChosen,
      builder: (context, isHovered) => SizedBox(
        height: NoteMetrics.suggestionTarget,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            suggestion.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (suggestion.note == null ? AppType.bodyItalic : AppType.body)
                .copyWith(
                  color: isHovered || isChosen ? colors.accent : colors.ink,
                ),
          ),
        ),
      ),
    ),
  );
}
