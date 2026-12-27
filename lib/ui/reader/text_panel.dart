import 'package:material_ui/material_ui.dart';

import '../../data/book_text.dart';
import '../../design/tokens.dart';
import '../widgets/word_button.dart';

/// The words that change how the text of an e-book looks. The page behind them
/// changes at once.
class TextPanel extends StatelessWidget {
  const TextPanel({super.key, required this.text, required this.onChanged});

  final BookText text;
  final ValueChanged<BookText> onChanged;

  static const _step = 1.1;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Text',
      child: MouseRegion(
        cursor: SystemMouseCursors.basic,
        child: Container(
          width: EbookMetrics.panelWidth,
          decoration: BoxDecoration(
            color: colors.paper,
            border: Border.all(color: colors.lineStrong),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: Space.l,
            vertical: Space.m,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _row(context, 'size', [
                _word(
                  context,
                  'smaller',
                  () => onChanged(text.copyWith(size: text.size / _step)),
                ),
                _word(
                  context,
                  'larger',
                  () => onChanged(text.copyWith(size: text.size * _step)),
                ),
                if ((text.size - 1).abs() > 0.01)
                  _word(
                    context,
                    'normal',
                    () => onChanged(text.copyWith(size: 1)),
                  ),
              ]),
              _choice(
                context,
                'letters',
                const {
                  TextFont.book: 'as in the book',
                  TextFont.garamond: 'garamond',
                },
                text.font,
                (font) => text.copyWith(font: font),
              ),
              _choice(
                context,
                'lines',
                const {
                  LineSpacing.close: 'close',
                  LineSpacing.normal: 'normal',
                  LineSpacing.open: 'open',
                },
                text.spacing,
                (spacing) => text.copyWith(spacing: spacing),
              ),
              _choice(
                context,
                'width',
                const {
                  LineWidth.narrow: 'narrow',
                  LineWidth.normal: 'normal',
                  LineWidth.wide: 'wide',
                },
                text.width,
                (width) => text.copyWith(width: width),
              ),
              _choice(
                context,
                'moving',
                const {
                  PageFlow.pages: 'by page',
                  PageFlow.scrolling: 'by scrolling',
                },
                text.flow,
                (flow) => text.copyWith(flow: flow),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _choice<T>(
    BuildContext context,
    String label,
    Map<T, String> choices,
    T chosen,
    BookText Function(T choice) change,
  ) => _row(context, label, [
    for (final MapEntry(key: choice, value: word) in choices.entries)
      _word(
        context,
        word,
        () => onChanged(change(choice)),
        isChosen: choice == chosen,
      ),
  ]);

  Widget _row(BuildContext context, String label, List<Widget> words) =>
      Semantics(
        container: true,
        explicitChildNodes: true,
        label: label,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: EbookMetrics.panelLabel,
              child: ExcludeSemantics(
                child: Text(
                  label,
                  style: AppType.hint.copyWith(
                    color: AppColors.of(context).inkSoft,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Wrap(spacing: ReaderMetrics.menuGap, children: words),
            ),
          ],
        ),
      );

  Widget _word(
    BuildContext context,
    String word,
    VoidCallback onPressed, {
    bool? isChosen,
  }) {
    final colors = AppColors.of(context);
    return WordButton(
      word,
      onPressed: onPressed,
      minHeight: Targets.listWord,
      color: isChosen == false ? colors.inkSoft : colors.ink,
      isUnderlined: isChosen ?? false,
      isSelected: isChosen,
    );
  }
}
