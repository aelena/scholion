import '../../data/idea_graph.dart';
import '../../data/note_text.dart';
import '../../data/zettel_repository.dart';
import '../../features/library/library_words.dart';

extension GraphNoteWords on GraphNote {
  String get name => title.isEmpty ? untitled : title;
}

extension GraphWords on IdeaGraph {
  /// `four themes, 19 quotes, nine books`
  String get label => [
    countOf(themes.length, 'theme'),
    countOf(quoteCount, 'quote'),
    countOf(bookCount, 'book'),
  ].join(', ');

  /// `8 quotes · 5 books`
  String labelOf(GraphNote theme) {
    String some(int count, String word) =>
        '$count $word${count == 1 ? '' : 's'}';
    return '${some(theme.quotes.length, 'quote')} · '
        '${some(booksOf(theme.quotes), 'book')}';
  }
}

extension QuoteWords on CitedPassage {
  /// The surname of the first author, or else the title.
  String get by {
    if (authors.isEmpty) return bookTitle;
    final names = authors.first.trim().split(RegExp(r'\s+'));
    var first = names.length - 1;
    while (first > 1 && _particles.contains(names[first - 1].toLowerCase())) {
      first--;
    }
    return names.skip(first).join(' ');
  }

  /// Words that belong to the surname behind them, as in `Le Bon`.
  static const _particles = {
    'da', 'de', 'del', 'della', 'den', 'der', 'di', 'du', 'la', 'le', //
    'ten', 'ter', 'van', 'von',
  };

  String get _oneLine => text.replaceAll(RegExp(r'\s+'), ' ').trim();

  /// The whole quote on one line.
  String get line => _oneLine.isEmpty ? 'A passage without words' : _oneLine;

  /// Its first words, for the graph.
  String get start {
    const most = 58;
    final all = line;
    if (all.length <= most) return all;
    final cut = all.lastIndexOf(' ', most);
    return '${all.substring(0, cut < most ~/ 2 ? most : cut).replaceFirst(RegExp(r'[\s.,;:!?–—-]+$'), '')}…';
  }
}
