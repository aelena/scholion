import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import '../../features/library/library_words.dart';
import 'word_button.dart';

/// One page of a list that would be too long to look through.
class ListPage {
  /// Page [wanted], or the last one when the list has become shorter.
  ListPage(int wanted, this.count)
    : index = wanted.clamp(0, math.max(0, (count - 1) ~/ size));

  static const size = 50;

  final int index;

  /// How much is in the whole list.
  final int count;

  int get start => index * size;
  int get length => math.min(size, count - start);
  bool get isOnly => count <= size;
  bool get isLast => start + length >= count;
}

/// `51 to 100 of 312 notes`, and the words that lead to the other pages.
class PageWords extends StatelessWidget {
  const PageWords({
    super.key,
    required this.page,
    this.singular,
    required this.onPage,
  });

  final ListPage page;

  /// One of what is counted, such as `note`. Null for the number alone.
  final String? singular;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final all = switch (singular) {
      final singular? => countOf(page.count, singular),
      null => '${page.count}',
    };
    final words = Semantics(
      liveRegion: true,
      child: Text(
        page.isOnly
            ? all
            : '${page.start + 1} to ${page.start + page.length} of $all',
        style: AppType.hint.copyWith(color: colors.inkFaint),
      ),
    );
    if (page.isOnly) return words;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.m,
      children: [
        words,
        if (page.index > 0)
          WordButton(
            'previous',
            onPressed: () => onPage(page.index - 1),
            minHeight: Targets.action,
          ),
        if (!page.isLast)
          WordButton(
            'next',
            onPressed: () => onPage(page.index + 1),
            minHeight: Targets.action,
          ),
      ],
    );
  }
}
