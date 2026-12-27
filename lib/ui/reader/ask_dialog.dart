import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import '../widgets/line_field.dart';
import '../widgets/sheets.dart';
import '../widgets/word_button.dart';

/// Asks for the page to go to. Null when the user thought better of it.
Future<int?> askPage(BuildContext context, {required int pageCount}) =>
    showWordDialog(
      context,
      label: 'Go to page',
      builder: (_) => _Ask<int>(
        label: 'page, 1 to $pageCount',
        action: 'go',
        keyboardType: TextInputType.number,
        read: (text) => switch (int.tryParse(text.trim())) {
          final page? when page >= 1 && page <= pageCount => page,
          _ => null,
        },
        error: 'Write a number from 1 to $pageCount.',
      ),
    );

/// Asks for the password of a protected book. It is used once and not kept.
Future<String?> askPassword(BuildContext context, {required bool isRetry}) =>
    showWordDialog(
      context,
      label: 'Password',
      builder: (_) => _Ask<String>(
        label: 'password of this book',
        action: 'open',
        isSecret: true,
        read: (text) => text.isEmpty ? null : text,
        error: 'That password did not open it.',
        showsError: isRetry,
      ),
    );

class _Ask<T> extends StatefulWidget {
  const _Ask({
    required this.label,
    required this.action,
    required this.read,
    required this.error,
    this.keyboardType,
    this.isSecret = false,
    this.showsError = false,
  });

  final String label;
  final String action;

  /// The answer in the text, or null when there is none.
  final T? Function(String text) read;
  final String error;
  final TextInputType? keyboardType;
  final bool isSecret;

  /// From the start, before anything is typed.
  final bool showsError;

  @override
  State<_Ask<T>> createState() => _AskState();
}

class _AskState<T> extends State<_Ask<T>> {
  final _text = TextEditingController();
  late bool _hasError = widget.showsError;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final answer = widget.read(_text.text);
    if (answer == null) {
      setState(() => _hasError = true);
    } else {
      Navigator.of(context).pop(answer);
    }
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): Navigator.of(context)
          .pop,
    },
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.l,
      children: [
        LineField(
          controller: _text,
          label: widget.label,
          error: _hasError ? widget.error : null,
          autofocus: true,
          isSecret: widget.isSecret,
          keyboardType: widget.keyboardType,
          onSubmitted: _submit,
        ),
        Wrap(
          spacing: LibraryMetrics.actionGap,
          children: [
            WordButton(
              widget.action,
              onPressed: _submit,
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
    ),
  );
}
