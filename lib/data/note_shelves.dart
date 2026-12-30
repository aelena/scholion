import 'idea_graph.dart';
import 'zettel.dart';
import 'zettel_repository.dart';

/// Notes that belong together, under the name of a theme or a book.
class Shelf {
  const Shelf({
    required this.id,
    required this.name,
    required this.notes,
    this.themeId,
    this.authors = const [],
  });

  /// Of the theme or the book. Empty for the notes that belong nowhere.
  final String id;

  /// Null for the notes that belong nowhere.
  final String? name;

  /// The note that is the theme. Null for a book.
  final String? themeId;
  final List<String> authors;

  /// The best to start with first. With a book, in the order of its pages.
  final List<ShelvedNote> notes;
}

/// A note, and with a book the first passage of it that the note cites.
typedef ShelvedNote = ({ZettelEntry note, CitedPassage? passage});

/// A note in a sequence, and where it stands: `2a1` continues `2a`.
typedef SequencedNote = ({ZettelEntry note, String number, int depth});

/// The notes as a box of cards has them: an index of themes, the notes on each
/// book, and notes that continue one another.
class NoteShelves {
  NoteShelves(this._graph, Iterable<ZettelEntry> entries)
    : _entries = {
        // A project gathers books. It is no note to shelve.
        for (final entry in entries)
          if (!entry.isProject || entry.isTheme) entry.id: entry,
      };

  final IdeaGraph _graph;
  final Map<String, ZettelEntry> _entries;

  /// Without the themes and projects.
  late final int noteCount = _entries.values
      .where((entry) => !entry.isTheme)
      .length;

  /// An index: each theme, and its notes with the best to start from first.
  /// Those are the notes that the theme itself links to, and then those that
  /// are linked with most others. Notes without a theme come last.
  late final List<Shelf> themes = () {
    final shelved = <String>{};
    final shelves = <Shelf>[];
    for (final theme in _graph.themes) {
      final entry = _entries[theme.id];
      if (entry == null) continue;
      final chosen = {for (final link in _graph.linksFrom(theme.id)) link.to};
      final ids = {
        ...chosen,
        for (final link in _graph.linksTo(theme.id)) link.from,
        for (final quote in theme.quotes)
          for (final note in _graph.notesOf(quote)) note.id,
      };
      final notes = _notes(ids)
        ..sort((a, b) {
          final (isA, isB) = (chosen.contains(a.id), chosen.contains(b.id));
          if (isA != isB) return isA ? -1 : 1;
          final byLinks = _linkCount(b.id).compareTo(_linkCount(a.id));
          return byLinks != 0 ? byLinks : _byName(a, b);
        });
      shelved.addAll(ids);
      shelves.add(
        Shelf(
          id: theme.id,
          name: entry.name,
          themeId: theme.id,
          notes: [for (final note in notes) (note: note, passage: null)],
        ),
      );
    }
    return [...shelves, ?_rest(shelved)];
  }();

  /// The notes that cite each book.
  late final List<Shelf> books = () {
    final shelved = <String>{};
    final books = <String, CitedPassage>{};
    final firsts = <String, Map<String, CitedPassage>>{};
    for (final entry in _entries.values) {
      if (entry.isTheme) continue;
      for (final quote in _graph.note(entry.id)?.quotes ?? const <String>[]) {
        final passage = _graph.passage(quote);
        if (passage == null) continue;
        shelved.add(entry.id);
        books[passage.bookId] ??= passage;
        final known = (firsts[passage.bookId] ??= {});
        final before = known[entry.id];
        if (before == null || CitedPassage.inBook(passage, before) < 0) {
          known[entry.id] = passage;
        }
      }
    }
    final sorted = books.values.toList()
      ..sort((a, b) {
        final byTitle = _compare(a.bookTitle, b.bookTitle);
        return byTitle != 0 ? byTitle : a.bookId.compareTo(b.bookId);
      });
    return [
      for (final book in sorted)
        Shelf(
          id: book.bookId,
          name: book.bookTitle,
          authors: book.authors,
          notes:
              [
                for (final note in _notes(firsts[book.bookId]!.keys))
                  (note: note, passage: firsts[book.bookId]![note.id]),
              ]..sort((a, b) {
                final first = firsts[book.bookId]!;
                final byPlace = CitedPassage.inBook(
                  first[a.note.id]!,
                  first[b.note.id]!,
                );
                return byPlace != 0 ? byPlace : _byName(a.note, b.note);
              }),
        ),
      ?_rest(shelved),
    ];
  }();

  /// Every note that continues another or is continued, each behind the one it
  /// continues, the oldest first. A note continues another when its link to it
  /// is `extends`. Themes gather notes and are in no sequence.
  late final List<SequencedNote> sequences = () {
    final before = <String, String>{};
    final after = <String, List<String>>{};
    for (final id in _entries.keys.toList()..sort()) {
      if (_entries[id]!.isTheme) continue;
      final to = _graph
          .linksFrom(id)
          .where(
            (link) =>
                link.relation == LinkRelation.extending &&
                !(_entries[link.to]?.isTheme ?? true) &&
                !_leadsTo(before, link.to, id),
          )
          .firstOrNull
          ?.to;
      if (to == null) continue;
      before[id] = to;
      (after[to] ??= []).add(id);
    }
    final rows = <SequencedNote>[];
    // Not by calling itself, because a sequence can be very long.
    final open = <({String id, String number, int depth})>[];
    var count = 0;
    for (final id in after.keys.toList()..sort()) {
      if (before.containsKey(id)) continue;
      open.add((id: id, number: '${++count}', depth: 0));
      while (open.isNotEmpty) {
        final (:id, :number, :depth) = open.removeLast();
        rows.add((note: _entries[id]!, number: number, depth: depth));
        final next = after[id] ?? const <String>[];
        for (var i = next.length - 1; i >= 0; i--) {
          open.add((
            id: next[i],
            // Letters and numbers take turns, as Luhmann wrote them.
            number: '$number${depth.isEven ? _letters(i) : i + 1}',
            depth: depth + 1,
          ));
        }
      }
    }
    return rows;
  }();

  late final _places = {
    for (final (index, row) in sequences.indexed) row.note.id: index,
  };

  /// The notes to read before and after [id] in its sequence.
  ({ZettelEntry? previous, ZettelEntry? next}) around(String id) {
    final place = _places[id];
    if (place == null) return (previous: null, next: null);
    final next = sequences.elementAtOrNull(place + 1);
    return (
      previous: sequences[place].depth == 0 ? null : sequences[place - 1].note,
      next: next == null || next.depth == 0 ? null : next.note,
    );
  }

  /// The notes that [id] continues, directly or not, which can therefore not
  /// continue it.
  Set<String> before(String id) {
    final place = _places[id];
    if (place == null) return const {};
    var depth = sequences[place].depth;
    final found = <String>{};
    for (var i = place - 1; i >= 0 && depth > 0; i--) {
      if (sequences[i].depth >= depth) continue;
      depth = sequences[i].depth;
      found.add(sequences[i].note.id);
    }
    return found;
  }

  static bool _leadsTo(Map<String, String> before, String from, String to) {
    for (String? at = from; at != null; at = before[at]) {
      if (at == to) return true;
    }
    return false;
  }

  /// `a` to `z`, then `aa`.
  static String _letters(int index) {
    final last = String.fromCharCode(0x61 + index % 26);
    return index < 26 ? last : '${_letters(index ~/ 26 - 1)}$last';
  }

  int _linkCount(String id) =>
      _graph.linksFrom(id).length + _graph.linksTo(id).length;

  Shelf? _rest(Set<String> shelved) {
    final notes = _notes(_entries.keys.where((id) => !shelved.contains(id)))
      ..sort(_byName);
    if (notes.isEmpty) return null;
    return Shelf(
      id: '',
      name: null,
      notes: [for (final note in notes) (note: note, passage: null)],
    );
  }

  /// Without the themes, which have an index of their own.
  List<ZettelEntry> _notes(Iterable<String> ids) => [
    for (final id in ids)
      if (_entries[id] case final note? when !note.isTheme) note,
  ];

  static int _byName(ZettelEntry a, ZettelEntry b) {
    final byName = _compare(a.name, b.name);
    return byName != 0 ? byName : a.id.compareTo(b.id);
  }

  static int _compare(String a, String b) =>
      a.toLowerCase().compareTo(b.toLowerCase());
}
