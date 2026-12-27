import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import 'pressable.dart';

/// An action or choice written as a lowercase word.
class WordButton extends StatelessWidget {
  const WordButton(
    this.word, {
    super.key,
    required this.onPressed,
    required this.minHeight,
    this.style = AppType.action,
    this.color,
    this.isUnderlined = false,
    this.isSelected,
    this.alignment = Alignment.centerLeft,
  });

  final String word;
  final VoidCallback? onPressed;
  final double minHeight;
  final TextStyle style;

  /// Defaults to ink.
  final Color? color;
  final bool isUnderlined;
  final bool? isSelected;

  /// Where a short word sits when its press area is wider than it is.
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Pressable(
      onPressed: onPressed,
      isSelected: isSelected,
      builder: (context, isHovered) {
        final shown = isHovered ? colors.accent : color ?? colors.ink;
        return ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: Targets.minWidth,
            minHeight: minHeight,
          ),
          child: Align(
            alignment: alignment,
            widthFactor: 1,
            heightFactor: 1,
            child: DecoratedBox(
              // The line box ends 6 px below the baseline, which is where the
              // design underlines.
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    width: LibraryMetrics.hairline,
                    color: isUnderlined ? shown : Colors.transparent,
                  ),
                ),
              ),
              child: Text(word, style: style.copyWith(color: shown)),
            ),
          ),
        );
      },
    );
  }
}
