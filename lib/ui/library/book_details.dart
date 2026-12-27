import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import '../../data/book.dart';
import '../../features/library/library_words.dart';
import '../widgets/balanced_text.dart';
import '../widgets/word_button.dart';

/// The selected book, at the right of the list.
class BookDetails extends StatelessWidget {
  const BookDetails({
    super.key,
    required this.book,
    required this.onEdit,
    required this.onRead,
    required this.onMore,
    this.projects = const [],
    this.isPhone = false,
  });

  final Book book;

  /// The names of the projects it is in.
  final List<String> projects;
  final VoidCallback onEdit;
  final VoidCallback onRead;
  final VoidCallback onMore;

  /// Fills a page of its own, instead of standing beside the list.
  final bool isPhone;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final mono = AppType.mono.copyWith(color: colors.inkFaint);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Selected book',
      child: SingleChildScrollView(
        padding: isPhone
            ? EdgeInsets.zero
            : const EdgeInsets.only(left: Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: BalancedText(
                book.title,
                style: AppType.detailTitle.copyWith(color: colors.ink),
              ),
            ),
            const SizedBox(height: Space.s),
            Text(
              book.authorLine,
              style: AppType.bodyItalic.copyWith(color: colors.inkSoft),
            ),
            const SizedBox(height: Space.s),
            Text(book.factsLabel, style: mono),
            for (final line in [
              ?book.series,
              book.tags.join(', '),
              if (projects.isNotEmpty) 'in ${projects.join(', ')}',
            ])
              if (line.isNotEmpty) ...[
                const SizedBox(height: Space.s),
                Text(line, style: AppType.hint.copyWith(color: colors.inkSoft)),
              ],
            const SizedBox(height: Space.l),
            Wrap(
              spacing: LibraryMetrics.actionGap,
              children: [
                WordButton(
                  book.openLabel,
                  onPressed: book.canRead || book.needsImport ? onRead : null,
                  minHeight: Targets.action,
                  isUnderlined: true,
                ),
                WordButton(
                  'edit',
                  onPressed: onEdit,
                  minHeight: Targets.action,
                ),
                WordButton(
                  'more',
                  onPressed: onMore,
                  minHeight: Targets.action,
                ),
              ],
            ),
            const SizedBox(height: Space.l),
            Container(height: LibraryMetrics.hairline, color: colors.line),
            const SizedBox(height: Space.l),
            Text(
              book.marksLabel,
              style: AppType.hint.copyWith(color: colors.inkFaint),
            ),
            for (final mark in book.recentMarks) ...[
              const SizedBox(height: Space.m),
              Text(
                mark.text,
                style: AppType.body.copyWith(
                  color: colors.ink,
                  backgroundColor: colors.wash,
                ),
              ),
              const SizedBox(height: Space.xs),
              Text(mark.place, style: mono),
            ],
          ],
        ),
      ),
    );
  }
}
