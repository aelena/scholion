import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';

/// A text field drawn as a single line to write on.
class LineField extends StatefulWidget {
  const LineField({
    super.key,
    required this.controller,
    this.label,
    this.hint,
    this.error,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.isMultiline = false,
    this.isSecret = false,
    this.focusNode,
    this.autofocus = false,
  });

  final TextEditingController controller;

  /// Stands above the line.
  final String? label;

  /// Stands on the line while it is empty.
  final String? hint;

  /// What has to be put right, or null.
  final String? error;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;
  final TextInputType? keyboardType;
  final bool isMultiline;

  /// Shows dots instead of the letters.
  final bool isSecret;

  /// For a parent that moves the focus here.
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  State<LineField> createState() => _LineFieldState();
}

class _LineFieldState extends State<LineField> {
  late final _ownFocus = FocusNode();
  FocusNode get _focus => widget.focusNode ?? _ownFocus;

  @override
  void dispose() {
    if (widget.focusNode == null) _ownFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final verticalPadding =
        (Targets.action - AppType.body.fontSize! * AppType.body.height!) / 2;
    final (label, error) = (widget.label, widget.error);
    final field = ListenableBuilder(
      listenable: _focus,
      builder: (context, field) => Container(
        // Its border takes up room, so the line never crosses a letter.
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: _focus.hasFocus || error != null
                  ? colors.accent
                  : colors.lineStrong,
            ),
          ),
        ),
        child: field,
      ),
      child: Semantics(
        label: label,
        child: TextField(
          controller: widget.controller,
          focusNode: _focus,
          autofocus: widget.autofocus,
          onChanged: widget.onChanged,
          onSubmitted: (_) => widget.onSubmitted?.call(),
          obscureText: widget.isSecret,
          keyboardType: widget.isMultiline
              ? TextInputType.multiline
              : widget.keyboardType,
          maxLines: widget.isMultiline ? null : 1,
          style: AppType.body.copyWith(color: colors.ink),
          decoration: InputDecoration(
            border: InputBorder.none,
            isDense: true,
            // Fills the height, so all of it can be tapped.
            contentPadding: EdgeInsets.symmetric(vertical: verticalPadding),
            hintText: widget.hint,
            hintStyle: AppType.bodyItalic.copyWith(color: colors.inkFaint),
          ),
        ),
      ),
    );
    if (label == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Text(
            label,
            style: AppType.hint.copyWith(color: colors.inkFaint),
          ),
        ),
        field,
        if (error != null)
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: AppType.hint.copyWith(color: colors.accent),
            ),
          ),
      ],
    );
  }
}
