import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import '../widgets/line_field.dart';
import '../widgets/word_button.dart';

/// A note while it is being written. It is kept at every pause and when the
/// editor goes away for any reason, so nothing has to be saved by hand.
class NoteEditor extends StatefulWidget {
  const NoteEditor({
    super.key,
    required this.note,
    required this.onChanged,
    required this.onDone,
  });

  final String note;

  /// Keeps the note as it is now. False when that failed, such as on a full
  /// disk, so that the next pause tries again.
  final bool Function(String note) onChanged;
  final VoidCallback onDone;

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  late final _text = TextEditingController(text: widget.note)
    ..selection = TextSelection.collapsed(offset: widget.note.length);
  final _focus = FocusNode();
  late final AppLifecycleListener _lifecycle;
  late String _kept = widget.note;
  Timer? _pause;

  @override
  void initState() {
    super.initState();
    // Autofocus would leave it with the page, which has it already.
    _focus.requestFocus();
    // The window may be closed from here, without this widget being told.
    _lifecycle = AppLifecycleListener(onInactive: _keep, onHide: _keep);
  }

  @override
  void dispose() {
    _pause?.cancel();
    _lifecycle.dispose();
    final (last, onChanged) = (_text.text, widget.onChanged);
    if (last != _kept) {
      // Those who listen cannot be rebuilt while this goes away.
      scheduleMicrotask(() => onChanged(last));
    }
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _keep() {
    _pause?.cancel();
    if (_text.text == _kept) return;
    if (widget.onChanged(_text.text)) _kept = _text.text;
  }

  void _onTyped(String _) {
    _pause?.cancel();
    _pause = Timer(Motion.saveRest, _keep);
  }

  void _done() {
    _keep();
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Before the library asks what is new in the book.
    onPopInvokedWithResult: (_, _) => _keep(),
    child: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _done,
        const SingleActivator(LogicalKeyboardKey.enter, control: true): _done,
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): _done,
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          LineField(
            controller: _text,
            hint: 'your own thoughts, or a link',
            focusNode: _focus,
            isMultiline: true,
            onChanged: _onTyped,
          ),
          WordButton('done', onPressed: _done, minHeight: Targets.action),
        ],
      ),
    ),
  );
}
