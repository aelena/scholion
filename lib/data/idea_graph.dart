import 'zettel.dart';
import 'zettel_repository.dart';

/// A note in the graph of ideas.
class GraphNote {
  const GraphNote({
    required this.id,
    required this.title,
    required this.isTheme,
    required this.quotes,
  });

  final String id;

  /// Empty when the user gave it none.
  final String title;
  final bool isTheme;

  /// The highlights it cites, in the order of their ids, which is the order
  /// they were made in.
  final List<String> quotes;
}

/// One note linking to another.
typedef GraphLink = ({String from, String to, LinkRelation relation});

/// A highlight that could belong to a theme, and the words that say so.
typedef Suggestion = ({CitedPassage passage, List<String> words});

/// Themes, the quotes they gather, and the notes around them. A quote that two
/// themes cite joins them.
class IdeaGraph {
  factory IdeaGraph({
    required Iterable<GraphNote> notes,
    required Map<String, CitedPassage> passages,
    required Iterable<GraphLink> links,
  }) {
    final sorted = notes.toList()
      ..sort((a, b) {
        final byTitle = a.title.toLowerCase().compareTo(b.title.toLowerCase());
        return byTitle != 0 ? byTitle : a.id.compareTo(b.id);
      });
    final all = {for (final note in sorted) note.id: note};
    final themes = [
      for (final note in sorted)
        if (note.isTheme) note,
    ];
    final themed = {for (final theme in themes) ...theme.quotes};
    final near = {
      for (final link in links) ...[
        if (all[link.from]?.isTheme ?? false) link.to,
        if (all[link.to]?.isTheme ?? false) link.from,
      ],
    };
    final others = [
      for (final note in sorted)
        if (!note.isTheme &&
            (near.contains(note.id) || note.quotes.any(themed.contains)))
          note,
    ];
    final citing = <String, List<GraphNote>>{};
    for (final note in [...themes, ...others]) {
      for (final quote in note.quotes) {
        (citing[quote] ??= []).add(note);
      }
    }
    final from = <String, List<GraphLink>>{};
    final to = <String, List<GraphLink>>{};
    for (final link in links) {
      if (!all.containsKey(link.from) || !all.containsKey(link.to)) continue;
      (from[link.from] ??= []).add(link);
      (to[link.to] ??= []).add(link);
    }
    return IdeaGraph._(all, themes, others, passages, citing, from, to);
  }

  const IdeaGraph._(
    this._all,
    this.themes,
    this.others,
    this._passages,
    this._citing,
    this._from,
    this._to,
  );

  final Map<String, GraphNote> _all;
  final Map<String, CitedPassage> _passages;
  final Map<String, List<GraphNote>> _citing;
  final Map<String, List<GraphLink>> _from;
  final Map<String, List<GraphLink>> _to;

  /// By title.
  final List<GraphNote> themes;

  /// The notes that are no theme but are linked with one, or cite one of its
  /// quotes. By title.
  final List<GraphNote> others;

  GraphNote? note(String id) => _all[id];
  CitedPassage? passage(String id) => _passages[id];

  List<GraphNote> themesOf(String quote) => [
    for (final note in _citing[quote] ?? const <GraphNote>[])
      if (note.isTheme) note,
  ];

  List<GraphNote> notesOf(String quote) => [
    for (final note in _citing[quote] ?? const <GraphNote>[])
      if (!note.isTheme) note,
  ];

  List<GraphLink> linksFrom(String note) => _from[note] ?? const [];
  List<GraphLink> linksTo(String note) => _to[note] ?? const [];

  GraphLink? link(String from, String to) =>
      linksFrom(from).where((link) => link.to == to).firstOrNull;

  /// The quotes of a theme, those that lead to most other themes and notes
  /// first.
  List<String> bestQuotes(GraphNote theme) {
    final weights = {
      for (final quote in theme.quotes)
        quote: themesOf(quote).length * 1000 + notesOf(quote).length,
    };
    return [...theme.quotes]..sort((a, b) {
      final byWeight = weights[b]!.compareTo(weights[a]!);
      return byWeight != 0 ? byWeight : a.compareTo(b);
    });
  }

  /// The other themes that share quotes with [theme], and how many. The most
  /// first.
  List<({GraphNote theme, int count})> sharing(GraphNote theme) {
    final counts = <GraphNote, int>{};
    for (final quote in theme.quotes) {
      for (final other in themesOf(quote)) {
        if (other.id == theme.id) continue;
        counts.update(other, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    // By title where they are equal, as [themes] is.
    return [
      for (final other in themes)
        if (counts[other] case final count?) (theme: other, count: count),
    ]..sort(
      (a, b) => a.count != b.count
          ? b.count.compareTo(a.count)
          : themes.indexOf(a.theme).compareTo(themes.indexOf(b.theme)),
    );
  }

  /// How many quotes the themes have, and from how many books.
  int get quoteCount =>
      _citing.keys.where((quote) => themesOf(quote).isNotEmpty).length;
  int get bookCount =>
      booksOf(_citing.keys.where((quote) => themesOf(quote).isNotEmpty));

  int booksOf(Iterable<String> quotes) =>
      {for (final quote in quotes) ?_passages[quote]?.bookId}.length;
}

final _word = RegExp(r'\p{L}{4,}', unicode: true);

/// Words that say little about what a sentence is about.
const _common = {
  'about', 'above', 'after', 'again', 'against', 'also', 'although', //
  'always', 'among', 'another', 'anything', 'away', 'because', 'become',
  'been', 'before', 'being', 'below', 'between', 'both', 'cannot', 'could',
  'does', 'doing', 'done', 'down', 'during', 'each', 'either', 'else',
  'even', 'ever', 'every', 'everything', 'from', 'gets', 'give', 'given',
  'goes', 'going', 'good', 'great', 'have', 'having', 'here', 'hers',
  'herself', 'himself', 'however', 'into', 'itself', 'just', 'keep',
  'know', 'known', 'less', 'like', 'long', 'made', 'make', 'makes',
  'making', 'many', 'might', 'more', 'most', 'much', 'must', 'myself',
  'neither', 'never', 'nothing', 'often', 'once', 'only', 'other', 'others',
  'ought', 'ours', 'over', 'perhaps', 'quite', 'rather', 'really', 'same',
  'seem', 'seems', 'shall', 'should', 'since', 'some', 'someone',
  'something', 'still', 'such', 'take', 'than', 'that', 'their', 'theirs',
  'them', 'themselves', 'then', 'there', 'therefore', 'these', 'they',
  'thing', 'things', 'this', 'those', 'though', 'through', 'thus',
  'together', 'under', 'until', 'unto', 'upon', 'very', 'want', 'well',
  'were', 'what', 'whatever', 'when', 'where', 'whether', 'which', 'while',
  'whole', 'whom', 'whose', 'will', 'with', 'within', 'without', 'would',
  'your', 'yours', 'yourself',
};

/// The words of [text] that may say what it is about, each once.
Iterable<String> uncommonWords(String text) => {
  for (final word in _word.allMatches(text.toLowerCase()))
    if (!_common.contains(word[0])) word[0]!,
};

/// `habits` as `habit`, so that both are found. Longer words with the same
/// beginning count too.
String stemOf(String word) =>
    word.length > 4 && word.endsWith('s') && !word.endsWith('ss')
    ? word.substring(0, word.length - 1)
    : word;
