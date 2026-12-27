import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../data/reading_position.dart';
import '../../../design/tokens.dart';
import '../../../features/reading/contents_entry.dart';
import '../reader_engine.dart';
import 'pdf_column_layout.dart';

/// Shows a PDF with pdfrx. The file is only ever read.
class PdfReaderEngine implements ReaderEngine {
  PdfReaderEngine({
    required File file,
    required this.start,
    required Future<String?> Function() askPassword,
    required this.onOpenLink,
  }) : _document = PdfDocumentRefFile(
         file.path,
         passwordProvider: askPassword,
       ) {
    _controller.addListener(_onMoved);
    _search.addListener(_onFound);
  }

  final ReadingPosition? start;

  /// Opens a web address from the book, which the user pressed.
  final void Function(Uri address) onOpenLink;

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

  /// The entries that lead somewhere, by page.
  List<ContentsEntry> _targets = const [];
  final _back = <ReadingPosition>[];
  ReadingPosition? _position;

  /// The entry last pressed, and how far the book was scrolled then. Near the
  /// end of a book an entry cannot reach the top of the window, so its place
  /// alone does not tell that the user chose it.
  (ContentsEntry, double)? _chosen;

  bool _isReady = false;
  bool _isUpdating = false;
  bool _isDisposed = false;

  @override
  ReadingPosition? get position => _position;

  @override
  Widget buildView(BuildContext context, {required VoidCallback onTap}) {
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
        normalizeMatrix: PdfColumnLayout.keepInside,
        darkMode: isDark ? _darkPages : null,
        pageDropShadow: null,
        pageBackgroundPaintCallbacks: [
          // In the dark a page is the paper itself.
          if (!isDark) (canvas, rect, _) => canvas.drawRect(rect, border),
        ],
        // Milestone 2 draws highlights and ink here, as measured in M0.
        pagePaintCallbacks: [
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
        // Selecting by touch waits for the row of words in Milestone 2. Until
        // then nothing could be done with the selection there.
        textSelectionParams: PdfTextSelectionParams(
          enabled: switch (defaultTargetPlatform) {
            TargetPlatform.android || TargetPlatform.iOS => false,
            _ => true,
          },
        ),
        onGeneralTap: (_, _, details) {
          if (details.type == PdfViewerGeneralTapType.tap) onTap();
          // Everything but a tap would open pdfrx's own menu.
          return details.type != PdfViewerGeneralTapType.tap;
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
      child: viewer,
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
    _position = ReadingPosition(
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

  void _restore(ReadingPosition position) {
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
    for (final notifier in [
      place,
      problem,
      contents,
      currentEntry,
      backPage,
      findState,
    ]) {
      notifier.dispose();
    }
  }
}
