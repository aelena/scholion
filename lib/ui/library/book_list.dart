import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import '../../features/library/book.dart';
import '../../features/library/library_words.dart';
import '../widgets/pressable.dart';
import '../widgets/word_button.dart';

/// The library as a typographic list, one hairline between rows.
class BookList extends StatelessWidget {
  const BookList({
    super.key,
    required this.books,
    required this.isPhone,
    this.selected,
    this.onSelected,
  });

  final List<Book> books;
  final bool isPhone;
  final Book? selected;

  /// Null while pressing a book does nothing.
  final ValueChanged<Book>? onSelected;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: 'Books',
    child: ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: books.length,
      itemBuilder: (context, index) {
        final book = books[index];
        final onSelected = this.onSelected;
        return _BookRow(
          book: book,
          isPhone: isPhone,
          isSelected: book == selected,
          onPressed: onSelected == null ? null : () => onSelected(book),
        );
      },
    ),
  );
}

class _BookRow extends StatelessWidget {
  const _BookRow({
    required this.book,
    required this.isPhone,
    required this.isSelected,
    required this.onPressed,
  });

  final Book book;
  final bool isPhone;
  final bool isSelected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final mono = AppType.mono.copyWith(color: colors.inkFaint);
    return Pressable(
      onPressed: onPressed,
      isSelected: isPhone ? null : isSelected,
      builder: (context, isHovered) => Container(
        constraints: const BoxConstraints(
          minHeight: LibraryMetrics.rowMinHeight,
        ),
        padding: const EdgeInsets.symmetric(
          vertical: LibraryMetrics.rowPadding,
        ),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.line)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          spacing: isPhone ? Space.m : Space.l,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title,
                    style: AppType.bookTitle.copyWith(
                      color: isSelected || isHovered
                          ? colors.accent
                          : colors.ink,
                    ),
                  ),
                  Text(
                    book.authorLine,
                    style: AppType.author.copyWith(color: colors.inkSoft),
                  ),
                ],
              ),
            ),
            if (isPhone) ...[
              if (book.isReading) Text('p. ${book.currentPage}', style: mono),
            ] else ...[
              Text(
                book.stateLabel,
                style: AppType.hint.copyWith(color: colors.inkFaint),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: LibraryMetrics.yearWidth,
                ),
                child: Text(
                  '${book.year ?? ''}',
                  textAlign: TextAlign.right,
                  style: mono,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One italic sentence and one action.
class EmptyLibrary extends StatelessWidget {
  const EmptyLibrary({
    super.key,
    required this.sentence,
    required this.action,
    required this.onPressed,
  });

  final String sentence;
  final String action;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topLeft,
    child: Padding(
      padding: const EdgeInsets.only(top: LibraryMetrics.rowPadding),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Space.m,
        children: [
          Text(
            sentence,
            style: AppType.bodyItalic.copyWith(
              color: AppColors.of(context).inkSoft,
            ),
          ),
          WordButton(action, onPressed: onPressed, minHeight: Targets.action),
        ],
      ),
    ),
  );
}
