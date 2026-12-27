import 'package:material_ui/material_ui.dart';

import '../../data/idea_graph.dart';
import '../../data/zettel.dart';
import '../../design/tokens.dart';
import '../../features/graph/graph_drawing.dart';
import '../../features/graph/graph_layout.dart';
import 'graph_words.dart';

const _wide = GraphSpacing(
  cell: GraphMetrics.cell,
  ring: GraphMetrics.ring,
  focusRing: GraphMetrics.focusRing,
  reach: GraphMetrics.reach,
  gap: GraphMetrics.gap,
  lineGap: GraphMetrics.lineGap,
  margin: GraphMetrics.margin,
  aspect: GraphMetrics.aspect,
  showsWords: true,
);

const _phone = GraphSpacing(
  cell: GraphMetrics.cellPhone,
  ring: GraphMetrics.ringPhone,
  focusRing: GraphMetrics.focusRingPhone,
  reach: GraphMetrics.reachPhone,
  gap: GraphMetrics.gapPhone,
  lineGap: GraphMetrics.lineGapPhone,
  margin: GraphMetrics.margin,
  aspect: GraphMetrics.aspectPhone,
  showsWords: false,
);

/// How things are written in the drawing, and how much room that takes.
class GraphItems {
  GraphItems({
    required this.graph,
    required this.isPhone,
    required this.textScaler,
  });

  final IdeaGraph graph;

  /// Quotes are dots, and names are smaller.
  final bool isPhone;
  final TextScaler textScaler;

  /// All themes, or the one with the id [theme].
  GraphDrawing draw(String? theme, {Suggestion? suggestion}) {
    final words = {
      for (final relation in LinkRelation.values)
        relation: _sizeOf(relation.label, AppType.hint),
    };
    final layout = GraphLayout(
      graph: graph,
      spacing: isPhone ? _phone : _wide,
      measure: (mark, id) => _measure(
        mark,
        id,
        isFocused: theme != null,
        suggested: suggestion?.passage.start,
      ),
      measureWord: (relation) {
        final size = words[relation]!;
        return Size(size.width + 2 * GraphMetrics.wordGap, size.height);
      },
    );
    return theme == null
        ? layout.all()
        : layout.one(
            theme,
            suggested: isPhone ? null : suggestion?.passage.annotationId,
          );
  }

  /// With [isFocused], one theme is drawn, and those around it are smaller.
  TextStyle styleOf(GraphMark mark, {required bool isFocused}) =>
      switch (mark) {
        GraphMark.center => isPhone ? AppType.bookTitle : AppType.noteTitle,
        GraphMark.theme when isFocused =>
          isPhone ? AppType.body : AppType.bookTitle,
        GraphMark.theme => isPhone ? AppType.bookTitle : AppType.detailTitle,
        GraphMark.note => AppType.bookTitle,
        _ => AppType.graphQuote,
      };

  Size _measure(
    GraphMark mark,
    String id, {
    required bool isFocused,
    String? suggested,
  }) {
    final style = styleOf(mark, isFocused: isFocused);
    switch (mark) {
      case GraphMark.center:
      case GraphMark.theme:
        return _sizeOf(
          graph.note(id)!.name,
          style,
          width: isPhone
              ? GraphMetrics.themeWidthPhone
              : GraphMetrics.themeWidth,
        );
      case GraphMark.note:
        return _under(
          _sizeOf(graph.note(id)!.name, style, width: GraphMetrics.noteWidth),
          _sizeOf(yourNote, AppType.hint),
        );
      case GraphMark.quote:
        final passage = graph.passage(id)!;
        return _under(
          _sizeOf(passage.start, style, width: GraphMetrics.quoteWidth),
          _sizeOf(passage.by, AppType.hint, width: GraphMetrics.quoteWidth),
        );
      case GraphMark.suggestion:
        final words = _sizeOf(
          suggested!,
          style,
          width: GraphMetrics.quoteWidth,
        );
        return Size(GraphMetrics.quoteWidth, words.height + 2 * Targets.action);
      case GraphMark.dot:
        return const Size.square(GraphMetrics.dot);
      case GraphMark.joint:
        return const Size.square(GraphMetrics.joint);
      case GraphMark.circle:
        return const Size.square(GraphMetrics.circle);
    }
  }

  static const yourNote = 'your note';

  static Size _under(Size a, Size b) =>
      Size(a.width > b.width ? a.width : b.width, a.height + b.height);

  Size _sizeOf(String text, TextStyle style, {double? width}) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      textWidthBasis: TextWidthBasis.longestLine,
    )..layout(maxWidth: width ?? double.infinity);
    // Rounded up, so that the same words never wrap where they are drawn.
    final size = Size(
      painter.width.ceilToDouble() + 1,
      painter.height.ceilToDouble(),
    );
    painter.dispose();
    return size;
  }
}
