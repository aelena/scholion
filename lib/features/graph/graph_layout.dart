import 'dart:math' as math;
import 'dart:ui';

import '../../data/idea_graph.dart';
import '../../data/zettel.dart';
import 'graph_drawing.dart';
import 'graph_space.dart';

/// How far things stand from each other.
class GraphSpacing {
  const GraphSpacing({
    required this.cell,
    required this.ring,
    required this.focusRing,
    required this.reach,
    required this.gap,
    required this.lineGap,
    required this.margin,
    required this.aspect,
    required this.showsWords,
  });

  /// From one theme to the next, across and down.
  final Size cell;

  /// From the edge of a theme's name to its dots.
  final double ring;

  /// From a theme on its own to its quotes, across and down.
  final Size focusRing;

  /// From a quote to the theme it leads to.
  final double reach;
  final double gap;

  /// Between a line and what it ends at.
  final double lineGap;
  final double margin;

  /// The width of the whole for one of its height.
  final double aspect;

  /// Whether quotes and links have room for words. Without it, quotes are
  /// dots.
  final bool showsWords;
}

/// The size of a mark for the note or highlight [id].
typedef MeasureMark = Size Function(GraphMark mark, String id);

/// Gives everything in the graph its place. The same graph always gets the
/// same places, so nothing about them has to be stored.
class GraphLayout {
  GraphLayout({
    required this.graph,
    required this.spacing,
    required this.measure,
    required this.measureWord,
  });

  final IdeaGraph graph;
  final GraphSpacing spacing;
  final MeasureMark measure;
  final Size Function(LinkRelation relation) measureWord;

  /// How many quotes a theme draws. The list has all of them.
  static const mostQuotes = 12;
  static const _mostNotes = 4;

  /// How many quotes that join the same themes are written out.
  static const _mostWords = 2;

  /// With more themes than this, none are, and each theme draws fewer quotes.
  /// The whole is too small to read them, and their lines would cover it.
  static const _mostThemesInFull = 12;
  static const _mostQuotesOfMany = 5;
  static const _mostNeighbours = 8;

  late GraphSpace _space;
  final _spots = <String, GraphSpot>{};

  void _begin() {
    _space = GraphSpace(gap: spacing.gap);
    _spots.clear();
  }

  void _settle(GraphMark mark, String id, Offset ideal) =>
      _spots[id] = GraphSpot(mark, id, _space.settle(ideal, measure(mark, id)));

  Offset _centerOf(String id) => _spots[id]!.rect.center;

  // All themes.

  GraphDrawing all() {
    _begin();
    final themes = graph.themes;
    final isInFull = themes.length <= _mostThemesInFull;
    final best = {
      for (final theme in themes)
        theme: graph
            .bestQuotes(theme)
            .take(isInFull ? mostQuotes : _mostQuotesOfMany)
            .toList(),
    };
    final drawn = {for (final quotes in best.values) ...quotes};
    final notes = _notesAround(themes);
    final centers = _places(themes);
    for (final theme in themes) {
      _settle(GraphMark.theme, theme.id, centers[theme.id]!);
    }

    // What joins themes stands between them, the ones with words first.
    final joining = [
      for (final quote in drawn)
        if (graph.themesOf(quote).length > 1) quote,
    ]..sort();
    final hasWords = spacing.showsWords && isInFull;
    final written = <String, int>{};
    final dots = <String>[];
    for (final quote in joining) {
      final key = graph.themesOf(quote).map((it) => it.id).join();
      final count = written.update(key, (it) => it + 1, ifAbsent: () => 1);
      if (!hasWords || count > _mostWords) {
        dots.add(quote);
      } else {
        _settle(GraphMark.quote, quote, _between(GraphMark.quote, quote));
      }
    }
    for (final note in notes) {
      final near = [
        for (final link in graph.linksFrom(note.id)) link.to,
        for (final link in graph.linksTo(note.id)) link.from,
        ...note.quotes,
      ].where(_spots.containsKey).toList();
      _settle(GraphMark.circle, note.id, _aside(note.id, near));
    }
    final links = _links();
    for (final quote in dots) {
      _settle(GraphMark.joint, quote, _between(GraphMark.joint, quote));
    }
    for (final theme in themes) {
      _surround(theme, [
        for (final quote in best[theme]!)
          if (!_spots.containsKey(quote)) quote,
      ]);
    }
    return _drawing([
      ..._quoteLines([...themes, ...notes]),
      ...links,
    ]);
  }

  /// The middle of the themes that a quote joins. Beside the line, when two of
  /// them are also linked themselves.
  Offset _between(GraphMark mark, String quote) {
    final themes = graph.themesOf(quote);
    var sum = Offset.zero;
    for (final theme in themes) {
      sum += _centerOf(theme.id);
    }
    final middle = sum / themes.length.toDouble();
    if (themes case [final a, final b]
        when graph.link(a.id, b.id) != null || graph.link(b.id, a.id) != null) {
      final way = _centerOf(b.id) - _centerOf(a.id);
      final aside = Offset(way.dy, -way.dx) / way.distance;
      final size = measure(mark, quote);
      return middle +
          aside *
              (aside.dx.abs() * size.width / 2 +
                  aside.dy.abs() * size.height / 2 +
                  spacing.ring / 2);
    }
    return middle;
  }

  /// Near the middle of what a note is joined with, where there is room.
  Offset _aside(String id, List<String> near) {
    if (near.isEmpty) return Offset.zero;
    var sum = Offset.zero;
    for (final other in near) {
      sum += _centerOf(other);
    }
    final middle = sum / near.length.toDouble();
    var best = middle;
    var most = double.negativeInfinity;
    for (var ring = 0; ring <= 6; ring++) {
      for (var i = 0; i < 16; i++) {
        final way = Offset.fromDirection(
          i * math.pi / 8,
          ring * spacing.ring / 2,
        );
        final room = _space.room(middle + way, spacing.ring);
        final worth = room - way.distance / 4;
        if (worth > most + 0.001) (best, most) = (middle + way, worth);
      }
    }
    return best;
  }

  /// The best connected notes of each theme.
  List<GraphNote> _notesAround(List<GraphNote> themes) {
    int weight(GraphNote note) =>
        graph.linksFrom(note.id).length +
        graph.linksTo(note.id).length +
        note.quotes.length;
    final near = <GraphNote>{};
    final others = {for (final note in graph.others) note.id: note};
    for (final theme in themes) {
      final around =
          {
            for (final link in graph.linksFrom(theme.id)) ?others[link.to],
            for (final link in graph.linksTo(theme.id)) ?others[link.from],
            for (final quote in theme.quotes) ...graph.notesOf(quote),
          }.toList()..sort((a, b) {
            final byWeight = weight(b).compareTo(weight(a));
            return byWeight != 0 ? byWeight : a.id.compareTo(b.id);
          });
      near.addAll(around.take(_mostNotes));
    }
    return near.toList()..sort((a, b) => a.id.compareTo(b.id));
  }

  /// Puts themes on a loose grid, those that share most next to each other.
  Map<String, Offset> _places(List<GraphNote> themes) {
    if (themes.isEmpty) return const {};
    final count = themes.length;
    final cell = spacing.cell;
    final columns = math
        .sqrt(count * spacing.aspect * cell.height / cell.width)
        .round()
        .clamp(1, count);
    final rows = (count / columns).ceil();
    final cells = [
      for (var row = 0; row < rows; row++)
        for (var column = 0; column < columns; column++)
          Offset(
            (column - (columns - 1) / 2) * cell.width,
            (row - (rows - 1) / 2) * cell.height,
          ),
    ];
    final number = {for (final (i, it) in themes.indexed) it.id: i};
    final pull = List.generate(count, (_) => List.filled(count, 0.0));
    void join(String a, String b, double weight) {
      final (first, second) = (number[a], number[b]);
      if (first == null || second == null || first == second) return;
      pull[first][second] += weight;
      pull[second][first] += weight;
    }

    for (final theme in themes) {
      for (final (theme: other, :count) in graph.sharing(theme)) {
        // Both of them say so.
        join(theme.id, other.id, count / 2);
      }
      for (final link in graph.linksFrom(theme.id)) {
        join(theme.id, link.to, 1);
      }
    }
    for (final note in graph.others) {
      final ends = {
        for (final link in graph.linksFrom(note.id)) link.to,
        for (final link in graph.linksTo(note.id)) link.from,
      }.where(number.containsKey).toList();
      for (final (i, a) in ends.indexed) {
        for (final b in ends.skip(i + 1)) {
          join(a, b, 0.5);
        }
      }
    }

    // In which cell each theme is, or -1.
    final at = List.filled(count, -1);
    double cost(int theme, int cell) {
      // Towards the middle, if nothing else decides.
      var sum = cells[cell].distance * 0.01;
      for (var other = 0; other < count; other++) {
        final weight = pull[theme][other];
        if (weight > 0 && other != theme && at[other] >= 0) {
          sum += weight * (cells[cell] - cells[at[other]]).distance;
        }
      }
      return sum;
    }

    final free = {for (var i = 0; i < cells.length; i++) i};
    final waiting = {for (var i = 0; i < count; i++) i};
    double weightOf(int theme) => pull[theme].fold(0, (a, b) => a + b);
    while (waiting.isNotEmpty) {
      // The one most drawn to those already there, then the busiest.
      final next = _least(waiting, (theme) {
        var drawn = 0.0;
        for (var other = 0; other < count; other++) {
          if (at[other] >= 0) drawn += pull[theme][other];
        }
        return -drawn * 1000 - weightOf(theme);
      });
      final cell = _least(free, (cell) => cost(next, cell));
      at[next] = cell;
      free.remove(cell);
      waiting.remove(next);
    }
    // Trade places as long as that brings friends closer.
    for (var pass = 0, moved = true; moved && pass < 20; pass++) {
      moved = false;
      for (var a = 0; a < count; a++) {
        for (var b = a + 1; b < count; b++) {
          final (here, there) = (at[a], at[b]);
          final before = cost(a, here) + cost(b, there);
          at[a] = there;
          at[b] = here;
          if (cost(a, there) + cost(b, here) < before - 0.001) {
            moved = true;
          } else {
            at[a] = here;
            at[b] = there;
          }
        }
      }
    }
    return {
      for (final (i, theme) in themes.indexed)
        theme.id: cells[at[i]] + _nudge(theme.id),
    };
  }

  static int _least(Iterable<int> items, double Function(int) cost) {
    var best = -1;
    var least = double.infinity;
    for (final item in items) {
      final its = cost(item);
      if (its < least) (best, least) = (item, its);
    }
    return best;
  }

  /// A little out of line, so that it reads as a constellation, not a table.
  Offset _nudge(String id) => Offset(
    (steadyNumber(id) - 0.5) * spacing.cell.width * 0.12,
    (steadyNumber('$id.') - 0.5) * spacing.cell.height * 0.16,
  );

  /// Dots around a theme, in the widest gaps between its other lines.
  void _surround(GraphNote theme, List<String> quotes) {
    if (quotes.isEmpty) return;
    final name = _spots[theme.id]!.rect;
    final used = <double>[
      for (final quote in theme.quotes)
        if (_spots[quote] case final spot?)
          (spot.rect.center - name.center).direction,
      for (final link in graph.linksFrom(theme.id))
        if (_spots[link.to] case final spot?)
          (spot.rect.center - name.center).direction,
      for (final link in graph.linksTo(theme.id))
        if (_spots[link.from] case final spot?)
          (spot.rect.center - name.center).direction,
    ];
    const directions = 48;
    for (final quote in quotes) {
      final size = measure(GraphMark.dot, quote);
      final far = 0.8 + 0.4 * steadyNumber(quote);
      final start = steadyNumber(theme.id);
      Rect? best;
      var bestAngle = 0.0;
      var widest = -1.0;
      for (var i = 0; i < directions; i++) {
        final angle = (i + start) * 2 * math.pi / directions;
        final place = Rect.fromCenter(
          center:
              name.center +
              Offset(
                math.cos(angle) * (name.width / 2 + spacing.ring * far),
                math.sin(angle) * (name.height / 2 + spacing.ring * far),
              ),
          width: size.width,
          height: size.height,
        );
        if (!_space.isFree(place)) continue;
        final direction = (place.center - name.center).direction;
        var room = math.pi;
        for (final other in used) {
          final between = (direction - other).abs() % (2 * math.pi);
          room = math.min(room, math.min(between, 2 * math.pi - between));
        }
        if (room > widest + 0.001) {
          (best, bestAngle, widest) = (place, direction, room);
        }
      }
      if (best == null) {
        _settle(GraphMark.dot, quote, name.center);
      } else {
        _space.take(best);
        _spots[quote] = GraphSpot(GraphMark.dot, quote, best);
        used.add(bestAngle);
      }
    }
  }

  // One theme.

  /// The theme [id] with its quotes around it, and the themes they lead to
  /// further out. [suggested] is a highlight to offer for it.
  GraphDrawing one(String id, {String? suggested}) {
    _begin();
    final theme = graph.note(id)!;
    _settle(GraphMark.center, id, Offset.zero);
    final quotes = graph.bestQuotes(theme).take(mostQuotes).toList();
    bool leads(String quote) => graph.themesOf(quote).length > 1;
    final notes = _notesAround([theme]);
    final inner = [
      for (final quote in quotes) quote,
      for (final note in notes) note.id,
    ];

    // Around the theme at equal angles. What leads further takes the corners,
    // where there is most room behind it.
    final count = inner.length + (suggested == null ? 0 : 1);
    final angles = [
      for (var i = 0; i < count; i++) math.pi / 2 + i * 2 * math.pi / count,
    ];
    if (suggested != null) angles.removeAt(0);
    double corner(double angle) => math.sin(2 * angle).abs();
    final corners = [...angles]
      ..sort((a, b) {
        final byCorner = (corner(b) * 1000).round().compareTo(
          (corner(a) * 1000).round(),
        );
        return byCorner != 0 ? byCorner : a.compareTo(b);
      });
    final angleOf = <String, double>{};
    void turn(String item, [double? toward]) {
      double off(double angle) => 1 - math.cos(angle - (toward ?? angle));
      final best = corners.reduce((a, b) => off(b) < off(a) - 0.001 ? b : a);
      corners.remove(angleOf[item] = best);
    }

    for (final quote in quotes.where(leads)) {
      turn(quote);
    }
    // A note next to the quotes it cites, so that its lines stay short.
    for (final note in notes) {
      var way = Offset.zero;
      for (final quote in note.quotes) {
        if (angleOf[quote] case final angle?) {
          way += Offset.fromDirection(angle);
        }
      }
      turn(note.id, way.distance < 0.001 ? null : way.direction);
      for (final quote in quotes) {
        if (!angleOf.containsKey(quote) && note.quotes.contains(quote)) {
          turn(quote, angleOf[note.id]);
        }
      }
    }
    for (final quote in quotes) {
      if (!angleOf.containsKey(quote)) turn(quote);
    }
    // More of them need a longer way round.
    final wider = math.max(1, count / 9);
    Offset around(double angle) => Offset(
      math.cos(angle) * spacing.focusRing.width * wider,
      math.sin(angle) * spacing.focusRing.height * wider,
    );

    if (suggested != null) {
      _settle(GraphMark.suggestion, suggested, around(math.pi / 2));
    }
    final words = spacing.showsWords;
    for (final quote in quotes) {
      _settle(
        words
            ? GraphMark.quote
            : leads(quote)
            ? GraphMark.joint
            : GraphMark.dot,
        quote,
        around(angleOf[quote]!),
      );
    }
    for (final note in notes) {
      _settle(
        words ? GraphMark.note : GraphMark.circle,
        note.id,
        around(angleOf[note.id]!),
      );
    }

    // Further out, behind what leads there.
    final outer = <String>{
      for (final quote in quotes)
        for (final other in graph.themesOf(quote)) other.id,
      for (final link in graph.linksFrom(id))
        if (graph.note(link.to)!.isTheme) link.to,
      for (final link in graph.linksTo(id))
        if (graph.note(link.from)!.isTheme) link.from,
    }..remove(id);
    for (final other in outer.take(_mostNeighbours)) {
      final before = [
        for (final quote in graph.note(other)!.quotes)
          if (_spots[quote] case final spot?) spot.rect.center,
      ];
      var toward = Offset.zero;
      for (final center in before) {
        toward += center;
      }
      final direction = toward.distance < 1
          ? steadyNumber(other) * 2 * math.pi
          : toward.direction;
      final from = before.isEmpty
          ? around(direction)
          : toward / before.length.toDouble();
      _settle(
        GraphMark.theme,
        other,
        from + Offset.fromDirection(direction, spacing.reach),
      );
    }
    final links = _links(around: id);
    return _drawing([
      ..._quoteLines([
        for (final spot in _spots.values)
          if (!spot.isQuote) graph.note(spot.id)!,
      ]),
      if (suggested != null) _line(GraphStroke.suggests, id, suggested),
      ...links,
    ]);
  }

  // Lines.

  List<GraphLine> _quoteLines(Iterable<GraphNote> notes) => [
    for (final note in notes)
      if (_spots.containsKey(note.id))
        for (final quote in note.quotes)
          if (_spots[quote] case final spot?
              when spot.mark != GraphMark.suggestion)
            _line(
              note.isTheme ? GraphStroke.gathers : GraphStroke.cites,
              note.id,
              quote,
            ),
  ];

  GraphLine _line(GraphStroke stroke, String from, String to) {
    final (a, b) = (_spots[from]!.rect, _spots[to]!.rect);
    return GraphLine(
      stroke,
      from: from,
      to: to,
      start: _edge(a, b.center, _spots[from]!.mark),
      end: _edge(b, a.center, _spots[to]!.mark),
    );
  }

  /// Where a line from the middle of [rect] towards [target] leaves it.
  Offset _edge(Rect rect, Offset target, GraphMark mark) {
    final way = target - rect.center;
    if (way.distance < 1) return rect.center;
    final isRound = switch (mark) {
      GraphMark.dot || GraphMark.joint || GraphMark.circle => true,
      _ => false,
    };
    if (isRound) {
      return rect.center + way / way.distance * (rect.width / 2);
    }
    final wide = rect.inflate(spacing.lineGap);
    final share = math.min(
      way.dx == 0 ? double.infinity : wide.width / 2 / way.dx.abs(),
      way.dy == 0 ? double.infinity : wide.height / 2 / way.dy.abs(),
    );
    return rect.center + way * math.min(share, 0.5);
  }

  /// The links between the notes that are drawn, or only those of the note
  /// [around]. Their words take the room that
  /// is left along the line.
  List<GraphLine> _links({String? around}) {
    final lines = <GraphLine>[];
    for (final id in _spots.keys.toList()..sort()) {
      for (final link in graph.linksFrom(id)) {
        if (!_spots.containsKey(link.to) || link.to == id) continue;
        if (around != null && id != around && link.to != around) continue;
        final bare = _line(GraphStroke.links, id, link.to);
        final word = _wordOn(
          bare,
          measureWord(link.relation),
          // Two that link to each other share one line.
          isBack: graph.link(link.to, id) != null && id.compareTo(link.to) > 0,
        );
        lines.add(
          GraphLine(
            GraphStroke.links,
            from: id,
            to: link.to,
            start: bare.start,
            end: bare.end,
            relation: link.relation,
            word: word,
          ),
        );
      }
    }
    return lines;
  }

  Rect _wordOn(GraphLine line, Size size, {required bool isBack}) {
    Rect at(double share) => Rect.fromCenter(
      center: Offset.lerp(line.start, line.end, share)!,
      width: size.width,
      height: size.height,
    );
    const shares = [0.5, 0.42, 0.58, 0.34, 0.66, 0.26, 0.74];
    for (final share in shares) {
      final place = at(share);
      if (_space.isFree(place)) {
        _space.take(place);
        return place;
      }
    }
    // It has to stand on the line to belong to it.
    final place = at(isBack ? 0.3 : 0.5);
    _space.take(place);
    return place;
  }

  GraphDrawing _drawing(List<GraphLine> lines) {
    Rect? all;
    for (final rect in [
      for (final spot in _spots.values) spot.rect,
      for (final line in lines) ?line.word,
    ]) {
      all = all?.expandToInclude(rect) ?? rect;
    }
    if (all == null) {
      return const GraphDrawing(size: Size.zero, spots: [], lines: []);
    }
    final bounds = all.inflate(spacing.margin);
    final shift = -bounds.topLeft;
    return GraphDrawing(
      size: bounds.size,
      spots: [
        for (final spot in _spots.values)
          GraphSpot(spot.mark, spot.id, spot.rect.shift(shift)),
      ],
      lines: [
        for (final line in lines)
          GraphLine(
            line.stroke,
            from: line.from,
            to: line.to,
            start: line.start + shift,
            end: line.end + shift,
            relation: line.relation,
            word: line.word?.shift(shift),
          ),
      ],
    );
  }
}
