import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/ink.dart';
import '../../design/tokens.dart';
import '../widgets/word_button.dart';
import 'mark_words.dart';

/// The colours of the pen, the slider for its width and the eraser, while the
/// pen is out.
class PenTools extends StatelessWidget {
  const PenTools({
    super.key,
    required this.pen,
    required this.onChanged,
    required this.onHeld,
    required this.isErasing,
    required this.onErase,
    this.isPhone = false,
  });

  final Pen pen;
  final ValueChanged<Pen> onChanged;

  /// The slider is held, or let go.
  final ValueChanged<bool> onHeld;

  final bool isErasing;

  /// Takes the eraser, or the pen again.
  final VoidCallback onErase;

  /// Two rows on a phone.
  final bool isPhone;

  @override
  Widget build(BuildContext context) {
    final slider = PenWidthSlider(
      pen: pen,
      onChanged: (width) => onChanged(pen.copyWith(width: width)),
      onHeld: onHeld,
    );
    final dots = ColorDots.pens(
      current: isErasing ? null : pen.color,
      onChosen: (color) => onChanged(pen.copyWith(color: color)),
    );
    final colors = AppColors.of(context);
    final erase = WordButton(
      'erase',
      onPressed: onErase,
      minHeight: Targets.action,
      color: isErasing ? colors.ink : colors.inkSoft,
      isUnderlined: isErasing,
      isSelected: isErasing,
    );
    if (!isPhone) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        spacing: LibraryMetrics.actionGap,
        children: [
          dots,
          SizedBox(width: ReaderMetrics.penSliderWidth, child: slider),
          erase,
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          dots,
          Row(
            spacing: LibraryMetrics.actionGap,
            children: [
              Expanded(child: slider),
              erase,
            ],
          ),
        ],
      ),
    );
  }
}

/// A line that grows from the thinnest pen to the thickest, with a dot on it as
/// wide as the pen writes now.
class PenWidthSlider extends StatefulWidget {
  const PenWidthSlider({
    super.key,
    required this.pen,
    required this.onChanged,
    required this.onHeld,
  });

  final Pen pen;
  final ValueChanged<double> onChanged;
  final ValueChanged<bool> onHeld;

  @override
  State<PenWidthSlider> createState() => _PenWidthSliderState();
}

class _PenWidthSliderState extends State<PenWidthSlider> {
  bool _isFocused = false;

  static const _keyStep = 0.1;

  /// Each step to the right makes the pen thicker by the same factor, because
  /// the thin pens differ most.
  static final _range = math.log(Pen.thickest / Pen.thinnest);
  static double _placeOf(double width) =>
      math.log(width / Pen.thinnest) / _range;
  static double _widthAt(double place) =>
      Pen.thinnest * math.exp(place.clamp(0, 1) * _range);

  void _moveTo(Offset at) {
    final room = context.size!.width - 2 * _WidthLine.end;
    widget.onChanged(_widthAt((at.dx - _WidthLine.end) / room));
  }

  void _step(double by) =>
      widget.onChanged(_widthAt(_placeOf(widget.pen.width) + by));

  static String _say(double place) => '${(place * 100).round()}%';

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final place = _placeOf(widget.pen.width);
    return Semantics(
      slider: true,
      label: 'Width of the pen',
      value: _say(place),
      increasedValue: _say(math.min(1, place + _keyStep)),
      decreasedValue: _say(math.max(0, place - _keyStep)),
      onIncrease: () => _step(_keyStep),
      onDecrease: () => _step(-_keyStep),
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (value) => setState(() => _isFocused = value),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowRight): _Step(_keyStep),
          SingleActivator(LogicalKeyboardKey.arrowUp): _Step(_keyStep),
          SingleActivator(LogicalKeyboardKey.arrowLeft): _Step(-_keyStep),
          SingleActivator(LogicalKeyboardKey.arrowDown): _Step(-_keyStep),
        },
        actions: {
          _Step: CallbackAction<_Step>(onInvoke: (step) => _step(step.by)),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => _moveTo(details.localPosition),
          onHorizontalDragStart: (details) {
            widget.onHeld(true);
            _moveTo(details.localPosition);
          },
          onHorizontalDragUpdate: (details) => _moveTo(details.localPosition),
          onHorizontalDragEnd: (_) => widget.onHeld(false),
          onHorizontalDragCancel: () => widget.onHeld(false),
          child: SizedBox(
            height: ReaderMetrics.penSliderHeight,
            child: CustomPaint(
              painter: _WidthLine(
                place: place,
                width: widget.pen.width,
                line: colors.lineStrong,
                ink: colors.pens.of(widget.pen.color),
                ring: _isFocused ? colors.accent : colors.paper,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Step extends Intent {
  const _Step(this.by);

  final double by;
}

class _WidthLine extends CustomPainter {
  const _WidthLine({
    required this.place,
    required this.width,
    required this.line,
    required this.ink,
    required this.ring,
  });

  final double place;
  final double width;
  final Color line;
  final Color ink;
  final Color ring;

  /// Kept free at both ends for the dot.
  static const end = ReaderMetrics.swatch / 2 + ReaderMetrics.swatchRing;

  /// As thick as the pen writes on a page of the usual size.
  static double _thick(double width) => width * ReaderMetrics.pageWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    final room = size.width - 2 * end;
    canvas.drawPath(
      Path()
        ..moveTo(end, middle - _thick(Pen.thinnest) / 2)
        ..lineTo(end + room, middle - _thick(Pen.thickest) / 2)
        ..lineTo(end + room, middle + _thick(Pen.thickest) / 2)
        ..lineTo(end, middle + _thick(Pen.thinnest) / 2)
        ..close(),
      Paint()..color = line,
    );
    final at = Offset(end + room * place, middle);
    const radius = ReaderMetrics.swatch / 2;
    canvas
      ..drawCircle(at, radius + ReaderMetrics.swatchRing, Paint()..color = ring)
      ..drawCircle(at, radius, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(_WidthLine old) =>
      old.place != place ||
      old.line != line ||
      old.ink != ink ||
      old.ring != ring;
}
