import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';

/// Puts [child] just below [target], or above it near the bottom of the
/// window, and always inside the window.
class BesideTarget extends StatelessWidget {
  const BesideTarget({super.key, required this.target, required this.child});

  final Rect target;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      CustomSingleChildLayout(delegate: _Beside(target), child: child);
}

class _Beside extends SingleChildLayoutDelegate {
  const _Beside(this.target);

  final Rect target;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen().deflate(const EdgeInsets.all(Space.s));

  @override
  Offset getPositionForChild(Size size, Size child) {
    final gap = ReaderMetrics.menuDistance;
    // Clear of the words at the top and bottom, which may be shown.
    final top = ReaderMetrics.headerHeight;
    final bottom = size.height - ReaderMetrics.footerHeight;
    final below = target.bottom + gap;
    final above = target.top - gap - child.height;
    final y = below + child.height <= bottom
        ? below
        : above >= top
        ? above
        // Longer than the window.
        : bottom - child.height;
    return Offset(
      target.left.clamp(
        Space.s,
        math.max(Space.s, size.width - child.width - Space.s),
      ),
      math.max(y, math.min(top, size.height - child.height)),
    );
  }

  @override
  bool shouldRelayout(_Beside old) => old.target != target;
}

/// One end of a selection made by touch.
class SelectionHandle extends StatelessWidget {
  const SelectionHandle({super.key, required this.isStart});

  final bool isStart;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: ReaderMetrics.handleTarget,
    child: Align(
      // The corner that touches the text.
      alignment: isStart ? Alignment.bottomRight : Alignment.topLeft,
      child: Container(
        width: ReaderMetrics.swatch,
        height: ReaderMetrics.swatch,
        decoration: BoxDecoration(
          color: AppColors.of(context).accent,
          borderRadius: BorderRadius.only(
            topLeft: isStart ? _round : Radius.zero,
            topRight: _round,
            bottomLeft: _round,
            bottomRight: isStart ? Radius.zero : _round,
          ),
        ),
      ),
    ),
  );

  static const _round = Radius.circular(ReaderMetrics.swatch / 2);
}
