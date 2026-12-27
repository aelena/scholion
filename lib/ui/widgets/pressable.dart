import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';

/// Anything that can be pressed: mouse, finger, keyboard and screen reader,
/// with the thin focus outline from the design and no ripple.
///
/// With a null [onPressed] it looks the same but cannot be focused, and is
/// announced as unavailable.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.onPressed,
    required this.builder,
    this.isSelected,
  });

  final VoidCallback? onPressed;

  /// Announced as selected or not. Null when selection has no meaning here.
  final bool? isSelected;

  final Widget Function(BuildContext context, bool isHovered) builder;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final onPressed = widget.onPressed;
    final enabled = onPressed != null;
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: enabled,
        selected: widget.isSelected,
        child: FocusableActionDetector(
          enabled: enabled,
          mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
          onShowHoverHighlight: (value) => setState(() => _hovered = value),
          onShowFocusHighlight: (value) => setState(() => _focused = value),
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) => onPressed?.call(),
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onPressed,
            child: CustomPaint(
              foregroundPainter: _focused && enabled
                  ? _FocusOutline(AppColors.of(context).accent)
                  : null,
              child: widget.builder(context, _hovered && enabled),
            ),
          ),
        ),
      ),
    );
  }
}

class _FocusOutline extends CustomPainter {
  const _FocusOutline(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(
    (Offset.zero & size).inflate(LibraryMetrics.focusOffset),
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = LibraryMetrics.hairline,
  );

  @override
  bool shouldRepaint(_FocusOutline old) => old.color != color;
}
