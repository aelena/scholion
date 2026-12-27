import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import 'reader_engine.dart';

/// A thin bar at the right edge that can be grabbed. Pressing beside it goes
/// there. While it is held, the page number stands next to it.
class ReaderScrollBar extends StatefulWidget {
  const ReaderScrollBar({
    super.key,
    required this.engine,
    required this.onHeld,
  });

  final ReaderEngine engine;

  /// Told when the bar is grabbed or hovered, and when that ends.
  final ValueChanged<bool> onHeld;

  @override
  State<ReaderScrollBar> createState() => _ReaderScrollBarState();
}

class _ReaderScrollBarState extends State<ReaderScrollBar> {
  bool _isHovered = false;

  /// Where on the bar it was grabbed, from its top. Null while it is not.
  double? _grip;

  bool get _isActive => _isHovered || _grip != null;

  void _change(VoidCallback change) {
    final was = _isActive;
    setState(change);
    if (_isActive != was) widget.onHeld(_isActive);
  }

  void _release() {
    if (_grip == null) return;
    widget.engine.stopScrolling();
    _change(() => _grip = null);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => ValueListenableBuilder(
      valueListenable: widget.engine.place,
      builder: (context, place, _) {
        if (place == null || place.extent >= 1) return const SizedBox.shrink();
        return _bar(context, place, constraints.maxHeight);
      },
    ),
  );

  Widget _bar(BuildContext context, ReaderPlace place, double height) {
    final colors = AppColors.of(context);
    final length = (place.extent * height).clamp(
      ReaderMetrics.scrollBarMinLength,
      height,
    );
    final room = height - length;
    final top = place.offset * room;
    void scrollTo(double pointer) {
      if (room > 0) widget.engine.scrollTo((pointer - _grip!) / room);
    }

    final step = place.extent < 1 ? place.extent / (1 - place.extent) : 1.0;
    String pageAt(double offset) =>
        'page ${(1 + offset * (place.pageCount - 1)).round()} '
        'of ${place.pageCount}';
    return Semantics(
      container: true,
      slider: true,
      label: 'Place in the book',
      value: 'page ${place.page} of ${place.pageCount}',
      increasedValue: pageAt((place.offset + step).clamp(0, 1)),
      decreasedValue: pageAt((place.offset - step).clamp(0, 1)),
      onIncrease: () => widget.engine.scrollBy(1),
      onDecrease: () => widget.engine.scrollBy(-1),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: ReaderMetrics.scrollBarGrab,
            child: MouseRegion(
              onEnter: (_) => _change(() => _isHovered = true),
              onExit: (_) => _change(() => _isHovered = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragDown: (details) {
                  final pointer = details.localPosition.dy;
                  final isOnBar = pointer >= top && pointer <= top + length;
                  widget.engine.startScrolling();
                  _change(() => _grip = isOnBar ? pointer - top : length / 2);
                  if (!isOnBar) scrollTo(pointer);
                },
                onVerticalDragUpdate: (details) =>
                    scrollTo(details.localPosition.dy),
                onVerticalDragEnd: (_) => _release(),
                onVerticalDragCancel: _release,
                child: Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: top,
                      right: ReaderMetrics.scrollBarMargin,
                    ),
                    child: SizedBox(
                      key: const ValueKey('scroll bar'),
                      width: _isActive
                          ? ReaderMetrics.scrollBarWidthActive
                          : ReaderMetrics.scrollBarWidth,
                      height: length,
                      child: ColoredBox(
                        color: _isActive ? colors.inkSoft : colors.lineStrong,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Last, so that it does not displace the bar being held.
          if (_grip != null)
            Positioned(
              right: ReaderMetrics.scrollBarGrab,
              top: top,
              height: length,
              child: Center(
                child: ExcludeSemantics(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.paper,
                      border: Border.all(color: colors.lineStrong),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.s,
                        vertical: Space.xs,
                      ),
                      child: Text(
                        '${place.page}',
                        style: AppType.mono.copyWith(color: colors.ink),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
