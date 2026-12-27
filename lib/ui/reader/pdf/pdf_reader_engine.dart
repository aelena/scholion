import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Vertices;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../data/annotation.dart';
import '../../../data/book_text.dart';
import '../../../data/ink.dart';
import '../../../data/reading_position.dart';
import '../../../design/tokens.dart';
import '../../../features/reading/contents_entry.dart';
import '../beside_target.dart';
import '../ink_mesh.dart';
import '../reader_engine.dart';
import 'pdf_column_layout.dart';
import 'pdf_places.dart';
import 'pen_layer.dart';

/// Shows a PDF with pdfrx. The file is only ever read.
class PdfReaderEngine implements ReaderEngine {
  PdfReaderEngine({
    required File file,
    required this.start,
    required Future<String?> Function() askPassword,
    required this.onOpenLink,
    required this.onStroke,
    required this.onErase,
  }) : _document = PdfDocumentRefFile(
         file.path,
         passwordProvider: askPassword,
       ) {
    _controller.addListener(_onMoved);
    _search.addListener(_onFound);
  }

  final PdfPosition? start;

  /// Opens a web address from the book, which the user pressed.
  final void Function(Uri address) onOpenLink;

  /// A stroke was drawn on a page, between two times of the pointer's clock.
  final void Function(
    int pageIndex,
    InkStroke stroke,
    Duration start,
    Duration end,
  )
  onStroke;

  /// The eraser left only [strokes] of the ink with this [id].
  final void Function(String id, List<InkStroke> strokes) onErase;

  final PdfDocumentRef _document;
  final _controller = PdfViewerController();
  final _focus = FocusNode(debugLabel: 'PDF');
  late final _search = PdfTextSearcher(
    _controller,
    onNavigateToMatch: (_, match) => _showMatch(match),
  );

  @override
  final ValueNotifier<ReaderPlace?> place = ValueNotifier(null);
  @override
  final ValueNotifier<ReaderProblem?> problem = ValueNotifier(null);
  @override
  final ValueNotifier<List<ContentsEntry>?> contents = ValueNotifier(null);
  @override
  final ValueNotifier<ContentsEntry?> currentEntry = ValueNotifier(null);
  @override
  final ValueNotifier<int?> backPage = ValueNotifier(null);
  @override
  final ValueNotifier<FindState> findState = ValueNotifier(const FindState());
  @override
  final ValueNotifier<ReaderTarget?> target = ValueNotifier(null);

  /// What is drawn, by page.
  Map<int, List<Annotation>> _marks = const {};

  /// The selection that [target] holds.
  (PdfTextSelectionPoint, PdfTextSelectionPoint)? _targetRange;
  bool _isPointerDown = false;

  /// The entries that lead somewhere, by page.
  List<ContentsEntry> _targets = const [];
  final _back = <PdfPosition>[];
  PdfPosition? _position;

  /// The entry last pressed, and how far the book was scrolled then. Near the
  /// end of a book an entry cannot reach the top of the window, so its place
  /// alone does not tell that the user chose it.
  (ContentsEntry, double)? _chosen;

  bool _isReady = false;
  bool _isUpdating = false;
  bool _isDisposed = false;

  /// The anchors of a PDF name their page themselves.
  @override
  final ValueNotifier<Map<String, int?>> markPages = ValueNotifier(const {});

  @override
  ValueListenable<BookText>? get text => null;
  @override
  void setText(BookText _) {}

  @override
  bool get canDraw => true;

  @override
  ReadingPosition? get position => _position;

  @override
  Widget buildView(
    BuildContext context, {
    required VoidCallback onTap,
    required Widget? Function(BuildContext context, ReaderTarget target)
    menuFor,
  }) {
    final colors = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = Paint()
      ..color = colors.line
      ..style = PaintingStyle.stroke
      // As thin as the screen allows, at any zoom.
      ..strokeWidth = 0;
    final viewer = PdfViewer(
      _document,
      controller: _controller,
      initialPageNumber: start?.pageNumber ?? 1,
      params: PdfViewerParams(
        backgroundColor: colors.paper,
        layoutStrategy: const PdfColumnLayout(),
        normalizeMatrix: _keepInside,
        darkMode: isDark ? _darkPages : null,
        pageDropShadow: null,
        pageBackgroundPaintCallbacks: [
          // In the dark a page is the paper itself.
          if (!isDark) (canvas, rect, _) => canvas.drawRect(rect, border),
        ],
        pagePaintCallbacks: [
          (canvas, rect, page) =>
              _paintMarks(canvas, rect, page, colors: colors, isDark: isDark),
          (canvas, rect, page) => _paintFound(
            canvas,
            rect,
            page,
            colors: colors,
            // On white the first looks like multiply, without its cost: see
            // docs/decisions/m0-pdf.md.
            blend: isDark ? BlendMode.screen : BlendMode.modulate,
          ),
        ],
        linkHandlerParams: PdfLinkHandlerParams(
          onLinkTap: _followLink,
          linkColor: Colors.transparent,
          linkHoverColor: colors.link,
          // Only links that the book has. Guessing them from the text would
          // read the text of every page scrolled past.
          enableAutoLinkDetection: false,
        ),
        textSelectionParams: PdfTextSelectionParams(
          onTextSelectionChange: _onSelected,
          buildSelectionHandle: _handle,
        ),
        // The words beside the selection take its place.
        buildContextMenu: (_, _) => null,
        viewerOverlayBuilder: (context, size, _) => [
          if (_isPenOut)
            Positioned.fill(
              child: PenLayer(
                onDown: _onPenDown,
                onMove: _onPenMove,
                onUp: _onPenUp,
                onCancel: _onPenGone,
                live: _live,
                paint: (canvas) => _paintLive(canvas, colors),
              ),
            ),
          Positioned.fill(
            child: ValueListenableBuilder(
              valueListenable: target,
              builder: (context, target, _) {
                final place = target == null ? null : _placeOf(target);
                final menu = place == null ? null : menuFor(context, target!);
                return menu == null
                    ? const SizedBox.shrink()
                    : BesideTarget(target: place!, child: menu);
              },
            ),
          ),
        ],
        onGeneralTap: (_, _, details) {
          switch (details.type) {
            case PdfViewerGeneralTapType.tap:
              if (_press(details.documentPosition)) return true;
              if (target.value == null) onTap();
              clearTarget();
              return false;
            case PdfViewerGeneralTapType.secondaryTap:
              _press(details.documentPosition);
              return true;
            case PdfViewerGeneralTapType.longPress:
              // Selects the word under the finger.
              return details.tapOn != PdfViewerPart.nonSelectedText;
            case PdfViewerGeneralTapType.doubleTap:
              unawaited(_selectWord(details.documentPosition));
              return true;
          }
        },
        onKey: _onKey,
        keyHandlerParams: PdfViewerKeyHandlerParams(
          autofocus: true,
          focusNode: _focus,
        ),
        onViewerReady: (document, _) => _onReady(document),
        onDocumentLoadFinished: (_, succeeded) {
          if (!succeeded) _onFailed();
        },
        // The screen says what went wrong.
        errorBannerBuilder: (_, _, _, _) => const SizedBox.expand(),
      ),
    );
    return Theme(
      data: Theme.of(context).copyWith(
        textSelectionTheme: TextSelectionThemeData(
          selectionColor: colors.pageSelection,
        ),
      ),
      child: Listener(
        onPointerDown: (_) => _isPointerDown = true,
        onPointerMove: (_) => _onDragged(),
        onPointerUp: _onReleased,
        onPointerCancel: _onReleased,
        child: viewer,
      ),
    );
  }

  /// Black on white becomes the dark theme's ink on its paper. Pictures keep
  /// their colours, and so do scanned pages.
  static final _darkPages = PdfDarkModeSettings(
    toneCurve: PdfDarkModeToneCurve((lightness) {
      final ink = HSLColor.fromColor(AppColors.dark.ink).lightness;
      final paper = HSLColor.fromColor(AppColors.dark.paper).lightness;
      return ink + (paper - ink) * lightness;
    }),
  );

  void _onFailed() {
    final error = _document.resolveListenable().error;
    // It can be reported while the screen is being built.
    scheduleMicrotask(() {
      if (_isDisposed) return;
      problem.value = error is PdfPasswordException
          ? ReaderProblem.needsPassword
          : ReaderProblem.unreadable;
    });
  }

  Future<void> _onReady(PdfDocument document) async {
    if (_isDisposed) return;
    if (document.pages.isEmpty) {
      problem.value = ReaderProblem.unreadable;
      return;
    }
    if (start case final start?) _restore(start);
    _isReady = true;
    _onMoved();

    var entries = const <ContentsEntry>[];
    try {
      entries = _entriesOf(await document.loadOutline(), document.pages.length);
    } on Exception {
      // A broken table of contents must not stop anyone from reading.
    }
    if (_isDisposed) return;
    _targets = [
      for (final entry in allEntries(entries))
        if (entry.target != null) entry,
    ];
    // Stable, so entries on one page keep the order of the book.
    mergeSort(_targets, compare: (a, b) => _pageOf(a).compareTo(_pageOf(b)));
    contents.value = entries;
    _onMoved();
  }

  static List<ContentsEntry> _entriesOf(
    List<PdfOutlineNode> nodes,
    int pageCount,
  ) => [
    for (final node in nodes)
      () {
        final dest = _within(node.dest, pageCount);
        final title = node.title.replaceAll(_blanks, ' ').trim();
        return ContentsEntry(
          title: title.isEmpty ? '…' : title,
          target: dest,
          place: dest == null ? '' : '${dest.pageNumber}',
          children: _entriesOf(node.children, pageCount),
        );
      }(),
  ];

  static final _blanks = RegExp(r'[\s\x00-\x1f]+');

  /// [dest], unless it names a page the book does not have.
  static PdfDest? _within(PdfDest? dest, int pageCount) =>
      dest != null && dest.pageNumber >= 1 && dest.pageNumber <= pageCount
      ? dest
      : null;

  static int _pageOf(ContentsEntry entry) =>
      (entry.target! as PdfDest).pageNumber;

  // Where the window is.

  double get _zoom => _controller.currentZoom;
  double get _top => _controller.visibleRect.top;
  double get _bookHeight => _controller.documentSize.height;
  double get _windowHeight => _controller.viewSize.height / _zoom;
  double get _scrollable => math.max(0, _bookHeight - _windowHeight);

  /// The page at the height [y] of the column, and how far down that page.
  (int index, double y) _pageAt(double y) {
    final pages = _controller.layout.pageLayouts;
    var (low, high) = (0, pages.length - 1);
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      if (pages[middle].top <= y) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    final page = pages[low];
    return (low, ((y - page.top) / page.height).clamp(0, 1));
  }

  void _onMoved() {
    if (!_isReady || _isDisposed || _isUpdating) return;
    // pdfrx also moves the page while it lays itself out, when nothing that
    // listens may be rebuilt.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _isUpdating = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _isUpdating = false;
        _onMoved();
      });
      return;
    }
    if (!_controller.isReady) return;
    final (index, y) = _pageAt(_top + _windowHeight / 2);
    final isNormal = (_zoom - 1).abs() < 0.01;
    _position = PdfPosition(
      pageIndex: index,
      y: y,
      zoom: isNormal ? null : _zoom,
    );
    place.value = ReaderPlace(
      page: index + 1,
      pageCount: _controller.pageCount,
      offset: _scrollable == 0 ? 0 : (_top / _scrollable).clamp(0, 1),
      extent: math.min(1, _windowHeight / _bookHeight),
      isWholePage: !isNormal && _zoom <= _controller.minScale + 0.01,
    );
    currentEntry.value = _entryHere();
  }

  ContentsEntry? _entryHere() {
    if (_chosen case (final entry, final top) when (top - _top).abs() < 1) {
      return entry;
    }
    _chosen = null;
    // An entry counts once its heading is in the upper third of the window,
    // by which time most of what is in sight belongs to it.
    final (index, y) = _pageAt(_top + _windowHeight / 3);
    var (low, high) = (0, _targets.length);
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (_pageOf(_targets[middle]) <= index + 1) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    for (var i = low - 1; i >= 0; i--) {
      final dest = _targets[i].target! as PdfDest;
      if (dest.pageNumber <= index || _heightOf(dest) <= y) return _targets[i];
    }
    return null;
  }

  /// How far down its page [dest] points, from 0 to 1.
  double _heightOf(PdfDest dest) {
    final params = dest.params ?? const [];
    double? param(int index) => index < params.length ? params[index] : null;
    final (x, y) = switch (dest.command) {
      PdfDestCommand.xyz => (param(0), param(1)),
      PdfDestCommand.fitH || PdfDestCommand.fitBH => (null, param(0)),
      PdfDestCommand.fitR => (param(0), param(3)),
      _ => (null, null),
    };
    // A height left out arrives as 0, which would be the foot of the page.
    if (y == null || y <= 0) return 0;
    final page = _controller.pages[dest.pageNumber - 1];
    final offset = PdfPoint(x ?? 0, y).toOffset(page: page);
    return (offset.dy / page.height).clamp(0, 1);
  }

  // Going somewhere.

  /// Puts the height [y] of a page [below] pixels under the window's top.
  void _show(int index, double y, {required double below}) {
    final page = _controller.layout.pageLayouts[index];
    final matrix = _controller.value.clone()
      ..setEntry(1, 3, below - (page.top + y * page.height) * _zoom);
    // At once: an animation would race past every page in between.
    unawaited(
      _controller.goTo(
        _controller.makeMatrixInSafeRange(matrix, forceClamp: true),
        duration: Duration.zero,
      ),
    );
  }

  void _restore(PdfPosition position) {
    final index = math.min(position.pageIndex, _controller.pageCount - 1);
    _zoomTo(position.zoom ?? 1);
    _show(index, position.y, below: _controller.viewSize.height / 2);
  }

  /// Shows a whole page centred if it fits, or its top below the title.
  void _showTopOf(int index, double y) {
    final height = _controller.layout.pageLayouts[index].height * _zoom;
    final room = _controller.viewSize.height - height;
    _show(
      index,
      y,
      below: y == 0 && room >= 0 ? room / 2 : ReaderMetrics.headerHeight,
    );
  }

  Future<bool> _goToDest(PdfDest? dest) async {
    if (!_isReady || _within(dest, _controller.pageCount) == null) return false;
    final index = dest!.pageNumber - 1;
    // Until a page is loaded its size is a guess.
    await _controller.pages[index].ensureLoaded();
    if (_isDisposed || !_controller.isReady) return false;
    _remember();
    // The zoom a book asks for is ignored: the user chose one.
    _showTopOf(index, _heightOf(dest));
    return true;
  }

  void _followLink(PdfLink link) {
    if (link.dest != null) {
      unawaited(_goToDest(link.dest));
    } else if (link.url case final address?) {
      onOpenLink(address);
    }
  }

  @override
  Future<void> goToEntry(ContentsEntry entry) async {
    if (!await _goToDest(entry.target as PdfDest?)) return;
    _chosen = (entry, _top);
    _onMoved();
  }

  @override
  void goToPage(int page) {
    if (!_isReady) return;
    _remember();
    _showTopOf(page.clamp(1, _controller.pageCount) - 1, 0);
  }

  void _remember() {
    final here = _position;
    if (here == null) return;
    _back.add(here);
    backPage.value = here.pageNumber;
  }

  @override
  void goBack() {
    if (_back.isEmpty) return;
    final there = _back.removeLast();
    backPage.value = _back.lastOrNull?.pageNumber;
    // Zooming since then was a choice about now.
    _show(there.pageIndex, there.y, below: _controller.viewSize.height / 2);
  }

  @override
  void focus() => _focus.requestFocus();

  @override
  void startScrolling() {
    if (_isReady) _controller.beginUserScroll();
  }

  @override
  void scrollTo(double offset) {
    if (!_isReady) return;
    _controller.value = _controller.value.clone()
      ..setEntry(1, 3, -offset.clamp(0, 1) * _scrollable * _zoom);
  }

  @override
  void stopScrolling() {
    if (_isReady) _controller.endUserScroll();
  }

  @override
  void scrollBy(double screens) {
    if (!_isReady) return;
    final moved = _controller.value.clone();
    moved.setEntry(
      1,
      3,
      moved.entry(1, 3) - screens * _controller.viewSize.height,
    );
    _controller.value = moved;
  }

  /// Keys that pdfrx would turn into a jump to the next page, which skips the
  /// lower half of a page taller than the window.
  bool? _onKey(PdfViewerKeyHandlerParams _, LogicalKeyboardKey key, bool _) {
    final isShifted = HardwareKeyboard.instance.isShiftPressed;
    switch (key) {
      case LogicalKeyboardKey.pageDown:
        scrollBy(_keyScroll);
      case LogicalKeyboardKey.pageUp:
        scrollBy(-_keyScroll);
      case LogicalKeyboardKey.space:
        scrollBy(isShifted ? -_keyScroll : _keyScroll);
      case LogicalKeyboardKey.home:
        scrollTo(0);
      case LogicalKeyboardKey.end:
        scrollTo(1);
      default:
        return null;
    }
    return true;
  }

  /// Leaves the last lines in sight.
  static const _keyScroll = 0.85;

  // Zoom.

  static const _zoomStep = 1.2;

  void _zoomTo(double zoom) => unawaited(
    _controller.setZoom(
      _controller.centerPosition,
      zoom.clamp(_controller.minScale, _controller.maxScale),
      duration: Duration.zero,
    ),
  );

  @override
  void zoomIn() {
    if (_isReady) _zoomTo(_zoom * _zoomStep);
  }

  @override
  void zoomOut() {
    if (_isReady) _zoomTo(_zoom / _zoomStep);
  }

  @override
  void showFullWidth() {
    if (_isReady) _zoomTo(1);
  }

  @override
  void showWholePage() {
    final here = _position;
    if (!_isReady || here == null) return;
    _zoomTo(_controller.minScale);
    _showTopOf(here.pageIndex, 0);
  }

  // Finding.

  @override
  void find(String text) {
    if (!_isReady) return;
    if (text.trim().isEmpty) {
      _search.resetTextSearch();
      findState.value = const FindState();
      return;
    }
    // One way back, however many words are tried.
    if (!_search.hasMatches && _search.pattern == null) _remember();
    _search.startTextSearch(
      text.trim(),
      startPageNumber: _position!.pageNumber,
    );
    // It starts once the typing pauses.
    findState.value = const FindState(isRunning: true);
  }

  @override
  void findNext() => _findAt((_search.currentIndex ?? -1) + 1);

  @override
  void findPrevious() => _findAt((_search.currentIndex ?? 0) - 1);

  /// After the last match comes the first.
  void _findAt(int index) {
    final count = _search.matches.length;
    if (count > 0) unawaited(_search.goToMatchOfIndex(index % count));
  }

  Future<void> _showMatch(PdfPageTextRange match) async {
    final index = match.pageNumber - 1;
    final page = await _controller.pages[index].ensureLoaded();
    if (_isDisposed || !_controller.isReady) return;
    final top = match.bounds.toRect(page: page).top;
    final y = top / page.height;
    _show(index, y, below: _controller.viewSize.height / 3);
  }

  void _paintFound(
    Canvas canvas,
    Rect rect,
    PdfPage page, {
    required AppColors colors,
    required BlendMode blend,
  }) {
    final range = _search.getMatchesRangeForPage(page.pageNumber);
    if (range == null) return;
    for (var i = range.start; i < range.end; i++) {
      canvas.drawRect(
        _search.matches[i].bounds.toRectInDocument(page: page, pageRect: rect),
        Paint()
          ..blendMode = blend
          ..color = i == _search.currentIndex
              ? colors.foundCurrent
              : colors.found,
      );
    }
  }

  // Selecting and marking.

  PdfTextSelectionDelegate get _selection => _controller.textSelectionDelegate;

  (PdfTextSelectionPoint, PdfTextSelectionPoint)? get _selectedRange =>
      switch (_selection.textSelectionPointRange) {
        final range? => (range.start, range.end),
        null => null,
      };

  /// The words beside a selection go while another one is being made.
  void _onDragged() {
    if (target.value is SelectedWords &&
        _isReady &&
        _selectedRange != _targetRange) {
      target.value = null;
    }
  }

  void _onReleased(PointerEvent _) {
    _isPointerDown = false;
    // The viewer hears of it a moment later.
    scheduleMicrotask(_readSelection);
  }

  void _onSelected(PdfTextSelection _) {
    if (!_isPointerDown) unawaited(_readSelection());
  }

  Future<void> _selectWord(Offset position) async {
    await _selection.selectWord(position);
    await _readSelection();
  }

  /// More than this can be copied, but not marked.
  static const _maxPages = 20;

  Future<void> _readSelection() async {
    if (_isDisposed || !_isReady || !_controller.isReady) return;
    final range = _selectedRange;
    if (range == null) {
      if (target.value is SelectedWords) target.value = null;
      _targetRange = null;
      return;
    }
    if (range == _targetRange && target.value is SelectedWords) return;
    _targetRange = range;
    final first = range.$1.text.pageNumber;
    final last = range.$2.text.pageNumber;
    final passages = <Passage>[];
    if (last - first < _maxPages) {
      for (final part in await _selection.getSelectedTextRanges()) {
        final page = _controller.pages[part.pageNumber - 1];
        if (passageOf(part, page) case final passage?) passages.add(passage);
      }
      // It may have changed in the meantime.
      if (_isDisposed || range != _targetRange) return;
      if (passages.isEmpty) return;
    }
    target.value = SelectedWords(passages, canCopy: canCopy);
  }

  @override
  bool get canCopy => _isReady && _selection.isCopyAllowed;

  @override
  Future<void> copySelection() async {
    if (_isReady) await _selection.copyTextSelection();
  }

  @override
  void clearTarget() {
    _targetRange = null;
    if (_isReady && _controller.isReady && _selection.hasSelectedText) {
      unawaited(_selection.clearTextSelection());
    }
    if (target.value == null) return;
    target.value = null;
    _repaint();
  }

  /// Makes the annotation at [position] the target. The smallest one, because
  /// it may lie inside another.
  bool _press(Offset position) {
    if (!_isReady) return false;
    final (index, _) = _pageAt(position.dy);
    final on = _controller.layout.pageLayouts[index];
    final page = _controller.pages[index];
    Annotation? found;
    var size = double.infinity;
    for (final mark in _marks[index] ?? const <Annotation>[]) {
      final rects = mark.pdfAnchor!.rects;
      final isHit = mark.kind == AnnotationKind.ink
          ? _inkPlace(mark, page, on).contains(position)
          : rects.any((rect) => page.show(rect, on).contains(position));
      if (!isHit) {
        continue;
      }
      final area = rects.fold(
        0.0,
        (sum, rect) => sum + rect.width * rect.height,
      );
      if (area < size) (found, size) = (mark, area);
    }
    if (found == null) return false;
    _aimAt(found);
    return true;
  }

  void _aimAt(Annotation mark) {
    clearTarget();
    target.value = PressedMark(mark.id);
    _repaint();
  }

  @override
  void showMarks(List<Annotation> marks) {
    final byPage = <int, List<Annotation>>{};
    for (final mark in marks) {
      if (mark.pdfAnchor case final anchor?) {
        (byPage[anchor.pageIndex] ??= []).add(mark);
      }
    }
    _marks = byPage;
    if (target.value case PressedMark(:final id)
        when !marks.any((mark) => mark.id == id)) {
      target.value = null;
    }
    _repaint();
  }

  void _repaint() {
    if (_isReady && !_isDisposed && _controller.isReady) {
      _controller.invalidate();
    }
  }

  @override
  Future<void> goToMark(Annotation mark, {bool isPressed = true}) async {
    final anchor = mark.pdfAnchor;
    if (!_isReady ||
        anchor == null ||
        anchor.pageIndex >= _controller.pageCount) {
      return;
    }
    final page = await _controller.pages[anchor.pageIndex].ensureLoaded();
    if (_isDisposed || !_controller.isReady) return;
    final on = _controller.layout.pageLayouts[anchor.pageIndex];
    if (anchor.rects.isNotEmpty) {
      final place = page.show(anchor.rects.first, on);
      final seen = _controller.visibleRect;
      final isInSight =
          place.top > seen.top + ReaderMetrics.headerHeight / _zoom &&
          place.bottom < seen.bottom - ReaderMetrics.footerHeight / _zoom;
      if (!isInSight) {
        _remember();
        _show(
          anchor.pageIndex,
          (place.top - on.top) / on.height,
          below: _controller.viewSize.height / 3,
        );
      }
    }
    if (isPressed) _aimAt(mark);
  }

  /// Where [target] is in the window, or null when it is out of sight.
  Rect? _placeOf(ReaderTarget target) {
    if (!_controller.isReady) return null;
    final anchors = switch (target) {
      SelectedWords(:final passages) => [
        for (final passage in passages)
          if (passage.anchor case final PdfAnchor anchor) anchor,
      ],
      PressedMark(:final id) => [
        for (final marks in _marks.values)
          for (final mark in marks)
            if (mark.id == id) mark.pdfAnchor!,
      ],
    };
    Rect? all;
    for (final anchor in anchors) {
      if (anchor.pageIndex >= _controller.pageCount) continue;
      final page = _controller.pages[anchor.pageIndex];
      final on = _controller.layout.pageLayouts[anchor.pageIndex];
      for (final rect in anchor.rects) {
        final place = page.show(rect, on);
        all = all?.expandToInclude(place) ?? place;
      }
    }
    if (all == null) {
      // Everything is selected, so the words stand in the middle.
      return target is SelectedWords
          ? (Offset.zero & _controller.viewSize).deflate(
              _controller.viewSize.height / 3,
            )
          : null;
    }
    final window = Rect.fromPoints(
      _controller.documentToLocal(all.topLeft),
      _controller.documentToLocal(all.bottomRight),
    );
    return window.overlaps(Offset.zero & _controller.viewSize) ? window : null;
  }

  void _paintMarks(
    Canvas canvas,
    Rect on,
    PdfPage page, {
    required AppColors colors,
    required bool isDark,
  }) {
    final marks = _marks[page.pageNumber - 1];
    if (marks == null) return;
    final pressed = switch (target.value) {
      PressedMark(:final id) => id,
      _ => null,
    };
    for (final mark in marks) {
      if (mark.kind == AnnotationKind.ink) {
        _paintInk(canvas, on, page, mark, colors);
        if (mark.id == pressed) {
          canvas.drawRect(
            _inkPlace(mark, page, on),
            Paint()
              ..color = colors.accent
              ..style = PaintingStyle.stroke
              ..strokeWidth = LibraryMetrics.hairline / _zoom,
          );
        }
        continue;
      }
      if (mark.kind != AnnotationKind.highlight) continue;
      final wash = Paint()
        ..blendMode = isDark ? BlendMode.srcOver : BlendMode.modulate
        ..color = colors.markWashes.of(mark.color ?? HighlightColor.ochre);
      for (final rect in mark.pdfAnchor!.rects) {
        final place = page.show(rect, on);
        // Boxes around letters are tight, which looks mean.
        final room = place.shortestSide * ReaderMetrics.markRoom;
        canvas.drawRect(place.inflate(room), wash);
      }
      if (mark.id != pressed) continue;
      final line = Paint()
        ..color = colors.accent
        ..strokeWidth = LibraryMetrics.hairline / _zoom;
      for (final rect in mark.pdfAnchor!.rects) {
        final place = page.show(rect, on);
        canvas.drawLine(place.bottomLeft, place.bottomRight, line);
      }
    }
  }

  // The pen.

  @override
  bool get isPenOut => _isPenOut;
  bool _isPenOut = false;

  @override
  set isPenOut(bool value) {
    if (value) clearTarget();
    _isPenOut = value;
    _repaint();
  }

  StrokeInProgress? _drawing;
  (int, Offset)? _erasing;
  final _live = _Live();

  /// The page holds still under the pen, whatever the palm does.
  Matrix4 _keepInside(
    Matrix4 matrix,
    Size window,
    PdfPageLayout layout,
    PdfViewerController? controller,
  ) => _drawing != null && _controller.isReady
      ? _controller.value
      : PdfColumnLayout.keepInside(matrix, window, layout, controller);

  /// The page under [event], and the place on it as it is stored.
  (int, Offset)? _placeUnder(PointerEvent event, {int? on}) {
    final position = _controller.globalToDocument(event.position);
    if (position == null) return null;
    final index = on ?? _pageAt(position.dy).$1;
    final page = _controller.layout.pageLayouts[index];
    if (on == null && !page.contains(position)) return null;
    return (index, _controller.pages[index].stored(position, page));
  }

  void _onPenDown(PointerEvent event) {
    if (!_isReady || !_controller.isReady) return;
    final place = _placeUnder(event);
    if (place == null) return;
    if (target.value != null) clearTarget();
    if (event.kind == PointerDeviceKind.invertedStylus) {
      _erasing = place;
      _erase(event);
      return;
    }
    _drawing = StrokeInProgress(place.$1, event.timeStamp);
    _addPoint(event);
  }

  void _onPenMove(PointerEvent event) {
    if (_erasing != null) return _erase(event);
    _addPoint(event);
  }

  void _onPenUp(PointerEvent event) {
    _erasing = null;
    final done = _drawing;
    if (done == null) return;
    // Where the pen is lifted it no longer presses, so this is not a sample.
    _drawing = null;
    onStroke(done.pageIndex, done.stroke, done.startedAt, event.timeStamp);
    _live.changed();
  }

  /// The system took the pen away. What was written still counts.
  void _onPenGone() {
    _erasing = null;
    final done = _drawing;
    if (done == null) return;
    _drawing = null;
    final length = Duration(milliseconds: done.points.last.millis);
    // The page may be going away just now.
    scheduleMicrotask(() {
      onStroke(
        done.pageIndex,
        done.stroke,
        done.startedAt,
        done.startedAt + length,
      );
    });
  }

  void _addPoint(PointerEvent event) {
    final drawing = _drawing;
    if (drawing == null) return;
    final place = _placeUnder(event, on: drawing.pageIndex);
    if (place == null) return;
    drawing.points.add((
      x: place.$2.dx,
      y: place.$2.dy,
      pressure: pressureOf(event),
      millis: (event.timeStamp - drawing.startedAt).inMilliseconds,
    ));
    _live.changed();
  }

  void _erase(PointerEvent event) {
    final (index, last) = _erasing!;
    final place = _placeUnder(event, on: index);
    if (place == null) return;
    _erasing = place;
    final aspect = _controller.pages[index].aspect;
    Offset inWidths(Offset at) => Offset(at.dx, at.dy * aspect);
    for (final mark in [...?_marks[index]]) {
      final strokes = _inkOf(mark, _controller.pages[index])?.strokes;
      if (strokes == null) continue;
      final left = [
        for (final stroke in strokes)
          if (!touchesInk(stroke, inWidths(last), inWidths(place.$2), aspect))
            stroke,
      ];
      if (left.length < strokes.length) onErase(mark.id, left);
    }
  }

  /// Each piece of ink that was in sight, the latest last.
  final _inks = <String, _Ink>{};
  static const _maxInks = 300;

  /// The strokes of [mark], and the mesh that draws them.
  _Ink? _inkOf(Annotation mark, PdfPage page) {
    final payload = mark.ink;
    if (payload == null) return null;
    final known = _inks.remove(mark.id);
    if (known != null && identical(known.payload, payload)) {
      return _inks[mark.id] = known;
    }
    known?.mesh?.dispose();
    if (_inks.length >= _maxInks) {
      _inks.remove(_inks.keys.first)?.mesh?.dispose();
    }
    final strokes = decodeInk(payload);
    return _inks[mark.id] = (
      payload: payload,
      strokes: strokes,
      mesh: strokes == null ? null : inkMesh(strokes, page.aspect),
    );
  }

  @override
  InkPage? inkPageAt(int index) {
    if (!_isReady || !_controller.isReady || index >= _controller.pageCount) {
      return null;
    }
    final page = _controller.pages[index];
    return (aspect: page.aspect, quarters: page.rotation.index);
  }

  void _paintInk(
    Canvas canvas,
    Rect on,
    PdfPage page,
    Annotation mark,
    AppColors colors,
  ) {
    final mesh = _inkOf(mark, page)?.mesh;
    if (mesh == null) return;
    canvas.save();
    page.turnCanvas(canvas, on);
    canvas
      ..drawVertices(mesh, BlendMode.dst, Paint()..color = colors.penInk)
      ..restore();
  }

  /// A dot or a flat line needs room to be pressed.
  Rect _inkPlace(Annotation mark, PdfPage page, Rect on) => page
      .show(mark.pdfAnchor!.rects.firstOrNull ?? Rect.zero, on)
      .inflate(Space.xs);

  void _paintLive(Canvas canvas, AppColors colors) {
    final drawing = _drawing;
    if (drawing == null || !_controller.isReady) return;
    final page = _controller.pages[drawing.pageIndex];
    final on = _controller.layout.pageLayouts[drawing.pageIndex];
    final mesh = inkMesh([drawing.stroke], page.aspect);
    if (mesh == null) return;
    canvas.save();
    page.turnCanvas(
      canvas,
      Rect.fromPoints(
        _controller.documentToLocal(on.topLeft),
        _controller.documentToLocal(on.bottomRight),
      ),
    );
    canvas
      ..drawVertices(mesh, BlendMode.dst, Paint()..color = colors.penInk)
      ..restore();
    mesh.dispose();
  }

  /// A drop, instead of the blue triangles of pdfrx.
  Widget _handle(
    BuildContext context,
    PdfTextSelectionAnchor anchor,
    PdfViewerTextSelectionAnchorHandleState _,
  ) => SelectionHandle(isStart: anchor.type == PdfTextSelectionAnchorType.a);

  void _onFound() {
    if (_isDisposed || _search.pattern == null) return;
    findState.value = FindState(
      count: _search.matches.length,
      current: switch (_search.currentIndex) {
        final index? => index + 1,
        null => null,
      },
      isRunning: _search.isSearching,
    );
  }

  @override
  void dispose() {
    _isDisposed = true;
    _controller.removeListener(_onMoved);
    _search
      ..removeListener(_onFound)
      ..dispose();
    _focus.dispose();
    _live.dispose();
    for (final ink in _inks.values) {
      ink.mesh?.dispose();
    }
    for (final notifier in [
      place,
      problem,
      contents,
      currentEntry,
      backPage,
      findState,
      target,
      markPages,
    ]) {
      notifier.dispose();
    }
  }
}

typedef _Ink = ({Uint8List payload, List<InkStroke>? strokes, Vertices? mesh});

class _Live extends ChangeNotifier {
  void changed() => notifyListeners();
}
