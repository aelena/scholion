import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/idea_graph.dart';
import '../../design/tokens.dart';
import '../../features/graph/graph_drawing.dart';
import '../widgets/pressable.dart';
import '../widgets/word_button.dart';
import 'graph_items.dart';
import 'graph_place.dart';
import 'graph_words.dart';

/// The drawing, which can be moved around in and zoomed. Give each theme its
/// own key.
class GraphMap extends StatefulWidget {
  const GraphMap({
    super.key,
    required this.drawing,
    required this.items,
    required this.pick,
    required this.onPick,
    required this.onOpenTheme,
    this.suggestion,
    this.onKeep,
    this.onDismiss,
  });

  final GraphDrawing drawing;
  final GraphItems items;
  final GraphPick? pick;
  final ValueChanged<GraphPick?> onPick;
  final ValueChanged<String> onOpenTheme;
  final Suggestion? suggestion;
  final VoidCallback? onKeep;
  final VoidCallback? onDismiss;

  @override
  State<GraphMap> createState() => _GraphMapState();
}

class _GraphMapState extends State<GraphMap> {
  final _view = TransformationController();
  Size? _window;
  bool _isOverDot = false;

  IdeaGraph get _graph => widget.items.graph;
  bool get _isPhone => widget.items.isPhone;

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  double _fitting(Size window) => math.min(
    1,
    math.min(
      window.width / widget.drawing.size.width,
      window.height / widget.drawing.size.height,
    ),
  );

  /// All of it, or its middle when it would be too small to read.
  void _start(Size window) {
    if (window == _window) return;
    _window = window;
    final size = widget.drawing.size;
    final scale = math.max(
      _fitting(window),
      _isPhone ? GraphMetrics.startScalePhone : GraphMetrics.startScale,
    );
    _view.value = Matrix4.identity()
      ..translateByDouble(
        (window.width - size.width * scale) / 2,
        (window.height - size.height * scale) / 2,
        0,
        1,
      )
      ..scaleByDouble(scale, scale, scale, 1);
  }

  /// Moves what the keys reached into the window.
  void _reveal(Rect rect) {
    final window = _window;
    if (window == null) return;
    final shown = MatrixUtils.transformRect(_view.value, rect);
    double shift(double from, double to, double length) => from < Space.m
        ? Space.m - from
        : to > length - Space.m
        ? length - Space.m - to
        : 0;
    final (dx, dy) = (
      shift(shown.left, shown.right, window.width),
      shift(shown.top, shown.bottom, window.height),
    );
    if (dx == 0 && dy == 0) return;
    _view.value = Matrix4.translationValues(dx, dy, 0)..multiply(_view.value);
  }

  GraphSpot? _dotAt(Offset position) {
    final reach =
        GraphMetrics.dotTarget / math.min(1, _view.value.getMaxScaleOnAxis());
    GraphSpot? nearest;
    var least = reach;
    for (final spot in widget.drawing.spots) {
      if (!_isDrawn(spot)) continue;
      final distance = (spot.rect.center - position).distance;
      if (distance < least) (nearest, least) = (spot, distance);
    }
    return nearest;
  }

  static bool _isDrawn(GraphSpot spot) => switch (spot.mark) {
    GraphMark.dot || GraphMark.joint || GraphMark.circle => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final window = constraints.biggest;
      _start(window);
      final drawing = widget.drawing;
      return Semantics(
        container: true,
        explicitChildNodes: true,
        label: 'Graph of ideas. The list has everything that is in it.',
        child: InteractiveViewer(
          transformationController: _view,
          constrained: false,
          boundaryMargin: EdgeInsets.symmetric(
            horizontal: window.width,
            vertical: window.height,
          ),
          minScale: math.max(0.05, _fitting(window) / 2),
          maxScale: GraphMetrics.maxScale,
          child: SizedBox.fromSize(
            size: drawing.size,
            child: MouseRegion(
              cursor: _isOverDot ? SystemMouseCursors.click : MouseCursor.defer,
              onHover: (event) {
                final isOverDot = _dotAt(event.localPosition) != null;
                if (isOverDot != _isOverDot) {
                  setState(() => _isOverDot = isOverDot);
                }
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTapUp: (tap) =>
                    widget.onPick(switch (_dotAt(tap.localPosition)) {
                      final spot? => pickOf(spot.id),
                      null => null,
                    }),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _GraphPainter(
                            drawing: drawing,
                            colors: AppColors.of(context),
                            pick: widget.pick,
                            hasArrowsAtEnd: _isPhone,
                          ),
                        ),
                      ),
                    ),
                    for (final spot in drawing.spots)
                      if (!_isDrawn(spot))
                        _placed(spot.rect, _item(context, spot)),
                    for (final line in drawing.lines)
                      if (line.word case final word?)
                        if (!_isPhone || touches(line, widget.pick))
                          _placed(word, _word(context, line)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _placed(Rect rect, Widget child) => Positioned.fromRect(
    rect: rect,
    child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (hasFocus) {
        final isByKeys =
            FocusManager.instance.highlightMode ==
            FocusHighlightMode.traditional;
        if (hasFocus && isByKeys) _reveal(rect);
      },
      child: child,
    ),
  );

  Widget _word(BuildContext context, GraphLine line) {
    final colors = AppColors.of(context);
    final pick = (id: line.from, linkedTo: line.to);
    return ColoredBox(
      color: colors.paper,
      child: Pressable(
        onPressed: () => widget.onPick(pick),
        isSelected: widget.pick == pick,
        builder: (context, isHovered) => Text(
          line.relation!.label,
          textAlign: TextAlign.center,
          semanticsLabel:
              '${_graph.note(line.from)!.name} ${line.relation!.verb} '
              '${_graph.note(line.to)!.name}',
          style: AppType.hint.copyWith(
            color:
                isHovered ||
                    touches(line, chosenIn(widget.drawing, widget.pick))
                ? colors.accent
                : colors.inkSoft,
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, GraphSpot spot) {
    final colors = AppColors.of(context);
    final isPicked = widget.pick == pickOf(spot.id);
    final style = widget.items.styleOf(
      spot.mark,
      isFocused: widget.drawing.spots.any((it) => it.mark == GraphMark.center),
    );
    final hint = AppType.hint.copyWith(color: colors.inkFaint);
    switch (spot.mark) {
      case GraphMark.center:
      case GraphMark.theme:
      case GraphMark.note:
        final isTheme = spot.mark == GraphMark.theme;
        return ColoredBox(
          color: colors.paper,
          child: Pressable(
            onPressed: () => isTheme
                ? widget.onOpenTheme(spot.id)
                : widget.onPick(pickOf(spot.id)),
            isSelected: isTheme ? null : isPicked,
            builder: (context, isHovered) => Column(
              children: [
                Text(
                  _graph.note(spot.id)!.name,
                  textAlign: TextAlign.center,
                  style: style.copyWith(
                    color: isHovered || isPicked && spot.mark == GraphMark.note
                        ? colors.accent
                        : colors.ink,
                  ),
                ),
                if (spot.mark == GraphMark.note)
                  Text(GraphItems.yourNote, style: hint),
              ],
            ),
          ),
        );
      case GraphMark.quote:
        final passage = _graph.passage(spot.id)!;
        return ColoredBox(
          color: colors.paper,
          child: Pressable(
            onPressed: () => widget.onPick(pickOf(spot.id)),
            isSelected: isPicked,
            builder: (context, isHovered) => Column(
              children: [
                Text(
                  passage.start,
                  textAlign: TextAlign.center,
                  style: style.copyWith(
                    color: colors.ink,
                    backgroundColor: switch (passage.color) {
                      final color? => colors.markWashes.of(color),
                      null => null,
                    },
                  ),
                ),
                Text(
                  passage.by,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: hint.copyWith(
                    color: isHovered || isPicked ? colors.accent : null,
                  ),
                ),
              ],
            ),
          ),
        );
      case GraphMark.suggestion:
        final passage = widget.suggestion!.passage;
        return ColoredBox(
          color: colors.paper,
          child: Column(
            children: [
              Text(
                passage.start,
                textAlign: TextAlign.center,
                style: style.copyWith(color: colors.ink),
              ),
              Text(passage.by, style: hint),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: LibraryMetrics.actionGap,
                children: [
                  for (final (word, onPressed) in [
                    ('keep', widget.onKeep),
                    ('dismiss', widget.onDismiss),
                  ])
                    WordButton(
                      word,
                      onPressed: onPressed,
                      minHeight: Targets.action,
                      color: word == 'keep' ? null : colors.inkSoft,
                    ),
                ],
              ),
            ],
          ),
        );
      case GraphMark.dot:
      case GraphMark.joint:
      case GraphMark.circle:
        return const SizedBox.shrink();
    }
  }
}

/// Whether [line] is what the user chose, or goes to or from it.
bool touches(GraphLine line, GraphPick? pick) => switch (pick) {
  null => false,
  (:final id, linkedTo: null) => line.from == id || line.to == id,
  (:final id, :final linkedTo) =>
    line.relation != null && line.from == id && line.to == linkedTo,
};

/// What to draw in the accent. Every line touches the theme in the middle, so
/// choosing that one marks none.
GraphPick? chosenIn(GraphDrawing drawing, GraphPick? pick) =>
    pick != null &&
        pick.linkedTo == null &&
        drawing.spots.any(
          (it) => it.mark == GraphMark.center && it.id == pick.id,
        )
    ? null
    : pick;

class _GraphPainter extends CustomPainter {
  const _GraphPainter({
    required this.drawing,
    required this.colors,
    required this.pick,
    required this.hasArrowsAtEnd,
  });

  final GraphDrawing drawing;
  final AppColors colors;
  final GraphPick? pick;
  final bool hasArrowsAtEnd;

  @override
  void paint(Canvas canvas, Size size) {
    final chosen = chosenIn(drawing, pick);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = LibraryMetrics.hairline;
    for (final line in drawing.lines) {
      final isChosen = touches(line, chosen);
      pen.color = isChosen
          ? colors.accent
          : line.stroke == GraphStroke.links
          ? colors.inkSoft
          : colors.lineStrong;
      switch (line.stroke) {
        case GraphStroke.gathers:
          canvas.drawLine(line.start, line.end, pen);
        case GraphStroke.links:
          canvas.drawLine(line.start, line.end, pen);
          _arrow(canvas, line, pen);
        case GraphStroke.cites:
          _broken(
            canvas,
            line,
            pen,
            GraphMetrics.dotted,
            GraphMetrics.dottedGap,
          );
        case GraphStroke.suggests:
          _broken(canvas, line, pen, GraphMetrics.dash, GraphMetrics.dashGap);
      }
    }
    final fill = Paint();
    for (final spot in drawing.spots) {
      final isChosen = pick != null && pick == pickOf(spot.id);
      final color = isChosen ? colors.accent : colors.inkSoft;
      final (center, radius) = (spot.rect.center, spot.rect.width / 2);
      switch (spot.mark) {
        case GraphMark.dot || GraphMark.joint:
          canvas.drawCircle(center, radius, fill..color = color);
        case GraphMark.circle:
          canvas
            ..drawCircle(center, radius, fill..color = colors.paper)
            ..drawCircle(
              center,
              radius,
              pen..color = isChosen ? colors.accent : colors.ink,
            );
        case _:
      }
    }
  }

  /// Behind the word, on the side of the note it points to.
  void _arrow(Canvas canvas, GraphLine line, Paint pen) {
    final way = line.end - line.start;
    final length = way.distance;
    if (length < 1) return;
    final one = way / length;
    var at = length;
    if (line.word case final word? when !hasArrowsAtEnd) {
      // From the middle of the word to its edge along the line.
      final half = math.min(
        one.dx == 0 ? double.infinity : word.width / 2 / one.dx.abs(),
        one.dy == 0 ? double.infinity : word.height / 2 / one.dy.abs(),
      );
      at = math.min(
        length,
        (word.center - line.start).distance + half + GraphMetrics.arrowGap,
      );
    }
    final tip = line.start + one * at;
    for (final turn in const [0.5, -0.5]) {
      canvas.drawLine(
        tip,
        tip - Offset.fromDirection(one.direction + turn, GraphMetrics.arrow),
        pen,
      );
    }
  }

  void _broken(
    Canvas canvas,
    GraphLine line,
    Paint pen,
    double dash,
    double gap,
  ) {
    final way = line.end - line.start;
    final length = way.distance;
    if (length < 1) return;
    final one = way / length;
    final path = Path();
    for (var at = 0.0; at < length; at += dash + gap) {
      final from = line.start + one * at;
      final to = line.start + one * math.min(length, at + dash);
      path
        ..moveTo(from.dx, from.dy)
        ..lineTo(to.dx, to.dy);
    }
    canvas.drawPath(path, pen);
  }

  @override
  bool shouldRepaint(_GraphPainter old) =>
      old.drawing != drawing || old.colors != colors || old.pick != pick;
}
