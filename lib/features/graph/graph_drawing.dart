import 'dart:ui';

import '../../data/zettel.dart';

enum GraphMark {
  /// The theme in the middle, when only one is drawn.
  center,

  /// The name of a theme.
  theme,

  /// A quote with its words.
  quote,

  /// A quote as a dot.
  dot,

  /// A quote as a larger dot, because it joins themes.
  joint,

  /// One of the user's notes as a circle.
  circle,

  /// One of the user's notes by its title.
  note,

  /// A quote that the app suggests for the theme.
  suggestion,
}

/// Something in the graph, and where it stands.
class GraphSpot {
  const GraphSpot(this.mark, this.id, this.rect);

  final GraphMark mark;

  /// Of a note or a highlight.
  final String id;
  final Rect rect;

  bool get isQuote => switch (mark) {
    GraphMark.quote ||
    GraphMark.dot ||
    GraphMark.joint ||
    GraphMark.suggestion => true,
    _ => false,
  };
}

enum GraphStroke {
  /// From a theme to one of its quotes.
  gathers,

  /// From another note to a quote it cites.
  cites,

  /// From one note to another, with an arrow and a word.
  links,

  /// From a theme to a suggested quote.
  suggests,
}

class GraphLine {
  const GraphLine(
    this.stroke, {
    required this.from,
    required this.to,
    required this.start,
    required this.end,
    this.relation,
    this.word,
  });

  final GraphStroke stroke;

  /// The ids of what it joins. A quote is always [to].
  final String from;
  final String to;
  final Offset start;
  final Offset end;

  /// Only for a link between notes, with the place of its word.
  final LinkRelation? relation;
  final Rect? word;
}

/// Everything to draw, with the top left at zero.
class GraphDrawing {
  const GraphDrawing({
    required this.size,
    required this.spots,
    required this.lines,
  });

  final Size size;
  final List<GraphSpot> spots;
  final List<GraphLine> lines;

  /// The line of a link between two notes.
  GraphLine? link(String from, String to) => lines
      .where(
        (line) => line.relation != null && line.from == from && line.to == to,
      )
      .firstOrNull;
}
