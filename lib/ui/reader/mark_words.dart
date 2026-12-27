import 'package:material_ui/material_ui.dart';

import '../../data/annotation.dart';
import '../../data/ink.dart';
import '../../design/tokens.dart';
import '../../data/note_text.dart';
import '../widgets/pressable.dart';
import '../widgets/word_button.dart';

/// One word of a row, and what pressing it does.
typedef MarkWord = ({String word, VoidCallback onPressed});

/// The linked notes that cite each annotation of a book.
typedef CitingNotes = Map<String, List<({String id, String title})>>;

/// The titles of the linked notes that cite a highlight.
class CitingWords extends StatelessWidget {
  const CitingWords({super.key, required this.notes, required this.onOpened});

  final List<({String id, String title})> notes;
  final ValueChanged<String> onOpened;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Space.m,
    children: [
      for (final (:id, :title) in notes)
        WordButton(
          title.isEmpty ? untitled : title,
          onPressed: () => onOpened(id),
          minHeight: Targets.listWord,
          style: AppType.body,
          color: AppColors.of(context).inkSoft,
          isUnderlined: true,
        ),
    ],
  );
}

/// Whether something is written on [mark] that can go without it.
bool hasNoteOnIt(Annotation mark) =>
    mark.note != null && mark.kind != AnnotationKind.note;

/// What deletes all of [mark]. Beside `delete note` it has to say more.
String deleteWord(Annotation mark) =>
    hasNoteOnIt(mark) ? 'delete ${mark.kind.name}' : 'delete';

/// `ochre, p. 204`. The page of a mark in an e-book comes from [pages], and is
/// left out until it is known.
String placeLabel(Annotation mark, Map<String, int?> pages) => [
  switch (mark.kind) {
    AnnotationKind.highlight => mark.colorName ?? HighlightColor.ochre.name,
    AnnotationKind.note => 'note',
    AnnotationKind.ink => 'pen',
  },
  switch (mark.anchor) {
    PdfAnchor(:final pageIndex) => 'p. ${pageIndex + 1}',
    EpubAnchor() when !pages.containsKey(mark.id) => null,
    EpubAnchor() => switch (pages[mark.id]) {
      final page? => 'p. $page',
      null => 'unplaced',
    },
    null => 'unplaced',
  },
].nonNulls.join(', ');

/// The colours to choose from, as small circles.
class ColorDots<T extends Enum> extends StatelessWidget {
  const ColorDots({
    super.key,
    required this.values,
    required this.colorOf,
    required this.onChosen,
    this.current,
    required this.label,
  });

  /// The colours of a highlight.
  static Widget marks({
    required ValueChanged<HighlightColor> onChosen,
    HighlightColor? current,
  }) => ColorDots(
    values: HighlightColor.values,
    colorOf: (colors, color) => colors.marks.of(color),
    onChosen: onChosen,
    current: current,
    label: current == null ? 'Highlight in' : 'Change to',
  );

  /// The colours of the pen.
  static Widget pens({
    required ValueChanged<PenColor> onChosen,
    PenColor? current,
  }) => ColorDots(
    values: PenColor.values,
    colorOf: (colors, color) => colors.pens.of(color),
    onChosen: onChosen,
    current: current,
    label: 'Write in',
  );

  final List<T> values;
  final Color Function(AppColors colors, T color) colorOf;
  final ValueChanged<T> onChosen;

  /// The colour in use now, which gets a ring.
  final T? current;

  /// What a screen reader says before the name of the colour.
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final color in values)
          Semantics(
            label: '$label ${color.name}',
            child: Pressable(
              onPressed: () => onChosen(color),
              isSelected: current == null ? null : color == current,
              builder: (context, isHovered) => SizedBox(
                width: ReaderMetrics.swatchTarget,
                height: Targets.action,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(ReaderMetrics.swatchRing),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        width: LibraryMetrics.hairline,
                        color: isHovered || color == current
                            ? colors.ink
                            : Colors.transparent,
                      ),
                    ),
                    child: Container(
                      width: ReaderMetrics.swatch,
                      height: ReaderMetrics.swatch,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colorOf(colors, color),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The colours and words that float beside a selection or a highlight.
class MarkMenu extends StatelessWidget {
  const MarkMenu({
    super.key,
    required this.words,
    this.dots,
    this.isPhone = false,
  });

  final List<MarkWord> words;

  /// Null when there is nothing to colour.
  final Widget? dots;
  final bool isPhone;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Selection',
      child: MouseRegion(
        cursor: SystemMouseCursors.basic,
        child: Container(
          decoration: BoxDecoration(
            color: colors.paper,
            border: Border.all(color: colors.lineStrong),
          ),
          padding: EdgeInsets.symmetric(
            horizontal: isPhone
                ? ReaderMetrics.menuPadding
                : ReaderMetrics.menuPaddingWide,
            vertical: ReaderMetrics.menuPaddingVertical,
          ),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: isPhone ? Space.m : ReaderMetrics.menuGap,
            children: [
              ?dots,
              // Together, so that a phone never moves only the last one down.
              Wrap(
                spacing: isPhone ? Space.m : ReaderMetrics.menuGap,
                children: [
                  for (final (:word, :onPressed) in words)
                    WordButton(
                      word,
                      onPressed: onPressed,
                      minHeight: Targets.action,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
