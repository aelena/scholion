import 'package:material_ui/material_ui.dart';

/// Text whose lines are about equally long, so a title never leaves one word
/// alone on its last line.
class BalancedText extends StatelessWidget {
  const BalancedText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: constraints.maxWidth);
      final height = painter.height;

      // Find the narrowest width that needs no extra line. A word is never
      // broken, so stop at the longest one.
      var low = painter.minIntrinsicWidth.clamp(0.0, constraints.maxWidth);
      var high = constraints.maxWidth;
      while (high - low > 1) {
        final middle = (low + high) / 2;
        painter.layout(maxWidth: middle);
        if (painter.height > height) {
          low = middle;
        } else {
          high = middle;
        }
      }
      painter.dispose();
      return Align(
        alignment: AlignmentDirectional.centerStart,
        heightFactor: 1,
        child: SizedBox(
          width: high,
          child: Text(text, style: style),
        ),
      );
    },
  );
}
