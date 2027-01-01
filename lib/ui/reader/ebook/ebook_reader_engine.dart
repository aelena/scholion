import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/annotation.dart';
import '../../../data/ink.dart';
import '../../../data/book_text.dart';
import '../../../data/reading_position.dart';
import '../../../design/tokens.dart';
import '../../../features/reading/book_server.dart';
import '../../../features/reading/contents_entry.dart';
import '../beside_target.dart';
import '../reader_engine.dart';
import 'book_page.dart';

/// Shows an EPUB, MOBI or AZW3 book with foliate-js, in a web view that can
/// run nothing and reach nothing of the book's own: see [BookServer].
///
/// What happens in the page is in assets/reader/reader.js. The file is only
/// ever read.
class EbookReaderEngine implements ReaderEngine {
  EbookReaderEngine({
    required File file,
    required ReadingPosition? start,
    required BookText text,
    required this.onOpenLink,
    required this.onKey,
    required this.onText,
    BookPage? page,
  }) : _start = switch (start) {
         final EpubPosition start => start,
         _ => null,
       },
       _page = page ?? WebBookPage(),
       text = ValueNotifier(text) {
    unawaited(_serve(file));
    FocusManager.instance.addListener(_onFocusMoved);
  }

  final EpubPosition? _start;
  final BookPage _page;

  /// Opens a web address from the book, which the user pressed.
  final void Function(Uri address) onOpenLink;

  /// A key pressed in the page. False when it means nothing to the screen.
  final bool Function(KeyPress press) onKey;

  /// Keeps how the user likes the text.
  final ValueChanged<BookText> onText;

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
  @override
  final ValueNotifier<BookText> text;
  @override
  final ValueNotifier<Map<String, int?>> markPages = ValueNotifier(const {});

  final _focus = FocusNode(debugLabel: 'E-book');
  final _address = ValueNotifier<Uri?>(null);

  /// Where the target is in the window, or null when it is out of sight.
  final _box = ValueNotifier<Rect?>(null);
  BookServer? _server;
  EpubPosition? _position;
  final _back = <EpubPosition>[];
  List<Annotation> _marks = const [];
  Map<int, ContentsEntry> _entries = const {};
  int? _entry;
  String _selected = '';
  Map<String, Object?>? _look;
  Timer? _patience;
  bool _isOpen = false;

  /// Asked for before the book was open.
  (Annotation, bool)? _firstMark;
  String? _firstWords;
  bool _isHeld = false;
  bool _isDisposed = false;

  /// Far more than the page needs to start, even on a slow device.
  static const _startTime = Duration(seconds: 30);

  Future<void> _serve(File file) async {
    try {
      final server = await BookServer.start(file, load: rootBundle.load);
      if (_isDisposed) return await server.close();
      _server = server;
      _address.value = server.page;
      _patience = Timer(_startTime, _onFailed);
    } on Exception {
      _onFailed();
    }
  }

  void _onFailed() {
    if (_isDisposed) return;
    _patience?.cancel();
    problem.value = ReaderProblem.unreadable;
  }

  @override
  ReadingPosition? get position => _position;

  @override
  Widget buildView(
    BuildContext context, {
    required VoidCallback onTap,
    required Widget? Function(BuildContext context, ReaderTarget target)
    menuFor,
  }) {
    _onTap = onTap;
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKeyEvent,
      child: ValueListenableBuilder(
        valueListenable: text,
        builder: (context, text, _) {
          _setLook(_lookOf(context, text));
          return Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: AppColors.of(context).paper),
              ValueListenableBuilder(
                valueListenable: _address,
                builder: (context, address, _) => address == null
                    ? const SizedBox.expand()
                    : _view ??= _page.build(address, _onMessage, _onFailed),
              ),
              ListenableBuilder(
                listenable: Listenable.merge([target, _box]),
                builder: (context, _) {
                  final (about, box) = (target.value, _box.value);
                  final menu = about == null || box == null
                      ? null
                      : menuFor(context, about);
                  return menu == null
                      ? const SizedBox.shrink()
                      : BesideTarget(target: box!, child: menu);
                },
              ),
            ],
          );
        },
      ),
    );
  }

  /// Built once: another one would load the book again.
  Widget? _view;
  VoidCallback? _onTap;

  // How it looks.

  static Map<String, Object?> _lookOf(BuildContext context, BookText text) {
    final colors = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final size =
        MediaQuery.textScalerOf(context).scale(EbookMetrics.textSize) *
        text.size;
    return {
      'isDark': isDark,
      'paper': _css(colors.paper),
      'ink': _css(colors.ink),
      'line': _css(colors.lineStrong),
      'accent': _css(colors.accent),
      'selection': _css(colors.pageSelection),
      'found': _css(colors.found),
      'foundCurrent': _css(colors.foundCurrent),
      'washes': {
        for (final color in HighlightColor.values)
          color.name: _css(colors.markWashes.of(color)),
      },
      'size': size,
      'font': text.font.name,
      'lines': EbookMetrics.lineHeight(text.spacing),
      'forcesLines': text.spacing != LineSpacing.normal,
      'width': (EbookMetrics.lineWidth(text.width) * size).round(),
      'flow': text.flow.name,
      'margin': ReaderMetrics.headerHeight,
    };
  }

  static String _css(Color color) {
    int part(double value) => (value * 255).round();
    return 'rgba(${part(color.r)}, ${part(color.g)}, ${part(color.b)}, '
        '${color.a.toStringAsFixed(3)})';
  }

  void _setLook(Map<String, Object?> look) {
    if (_look != null && '$look' == '$_look') return;
    _look = look;
    if (_isOpen) _page.call('setLook', [look]);
  }

  void _setText(BookText next) {
    if (next == text.value) return;
    text.value = next;
    onText(next);
  }

  @override
  void setText(BookText next) => _setText(next);

  // What the page says.

  void _onMessage(String type, Map<String, Object?> data) {
    if (_isDisposed) return;
    switch (type) {
      case 'ready':
        _page.call('open', [
          {'start': _start?.cfi, 'marks': _markList(), 'look': _look},
        ]);
      case 'opened':
        _patience?.cancel();
        _isOpen = true;
        // Either may have changed while the book was being opened.
        _page
          ..call('setLook', [_look])
          ..call('showMarks', [_markList()]);
        if (_firstMark case (final mark, final isPressed)) {
          _firstMark = null;
          goToMark(mark, isPressed: isPressed);
        }
        if (_firstWords case final words?) {
          _firstWords = null;
          find(words);
        }
      case 'failed':
        // Once it is open, something small went wrong, not the book.
        if (!_isOpen) _onFailed();
      case 'moved':
        _onMoved(data);
      case 'contents':
        final byId = <int, ContentsEntry>{};
        final all = _entriesOf(data['entries'], byId);
        _entries = byId;
        contents.value = all;
        currentEntry.value = _entries[_entry];
      case 'placed':
        if (data case {'id': final String id}) {
          markPages.value = {
            ...markPages.value,
            id: (data['page'] as num?)?.toInt(),
          };
        }
      case 'selected':
        _onSelected(data);
      case 'pressed':
        if (data case {'id': final String id}) {
          _box.value = _boxOf(data['box']);
          target.value = PressedMark(id);
        }
      case 'cleared':
        target.value = null;
      case 'tapped':
        _onTap?.call();
      case 'leaving':
        _remember();
      case 'address':
        if (Uri.tryParse('${data['href']}') case final address?) {
          onOpenLink(address);
        }
      case 'zoomed':
        data['isIn'] == true ? zoomIn() : zoomOut();
      case 'key':
        if (KeyPress.tryParse(data) case final press?) _onPress(press);
      case 'found':
        findState.value = FindState(
          count: (data['count'] as num?)?.toInt() ?? 0,
          current: (data['current'] as num?)?.toInt(),
          isRunning: data['isRunning'] == true,
        );
    }
  }

  void _onMoved(Map<String, Object?> data) {
    if (data case {
      'page': final num page,
      'pageCount': final num pageCount,
      'offset': final num offset,
      'extent': final num extent,
    }) {
      if (data['cfi'] case final String cfi) {
        final last = _position;
        if (last == null ||
            last.cfi != cfi ||
            last.pageNumber != page.toInt()) {
          _position = EpubPosition(
            cfi: cfi,
            pageNumber: page.toInt(),
            pageCount: pageCount.toInt(),
          );
        }
      }
      _entry = (data['entry'] as num?)?.toInt();
      currentEntry.value = _entries[_entry];
      _box.value = _boxOf(data['target']);
      // While the scroll bar is held, it knows better where it is.
      if (_isHeld) return;
      place.value = ReaderPlace(
        page: page.toInt(),
        pageCount: pageCount.toInt(),
        offset: offset.toDouble().clamp(0, 1),
        extent: extent.toDouble().clamp(0, 1),
        isWholePage: false,
      );
    }
  }

  static Rect? _boxOf(Object? data) => switch (data) {
    {
      'left': final num left,
      'top': final num top,
      'right': final num right,
      'bottom': final num bottom,
    } =>
      Rect.fromLTRB(
        left.toDouble(),
        top.toDouble(),
        right.toDouble(),
        bottom.toDouble(),
      ),
    _ => null,
  };

  static final _blanks = RegExp(r'[\s\x00-\x1f]+');

  static List<ContentsEntry> _entriesOf(
    Object? data,
    Map<int, ContentsEntry> byId,
  ) => [
    if (data case final List<Object?> list)
      for (final item in list)
        if (item case final Map<Object?, Object?> item)
          () {
            final title = '${item['title'] ?? ''}'
                .replaceAll(_blanks, ' ')
                .trim();
            final entry = ContentsEntry(
              title: title.isEmpty ? '…' : title,
              target: item['href'],
              place: switch (item['page']) {
                final num page => '${page.toInt()}',
                _ => '',
              },
              children: _entriesOf(item['children'], byId),
            );
            if (item['id'] case final num id) byId[id.toInt()] = entry;
            return entry;
          }(),
  ];

  // Going somewhere.

  void _remember() {
    final here = _position;
    if (here == null) return;
    _back.add(here);
    backPage.value = here.pageNumber;
  }

  @override
  void goToEntry(ContentsEntry entry) {
    if (entry.target == null) return;
    _remember();
    _page.call('goTo', [entry.target, int.tryParse(entry.place)]);
  }

  @override
  void goToPage(int page) {
    final count = place.value?.pageCount;
    if (count == null) return;
    _remember();
    _page.call('goToPage', [page.clamp(1, count)]);
  }

  @override
  void goBack() {
    if (_back.isEmpty) return;
    final there = _back.removeLast();
    backPage.value = _back.lastOrNull?.pageNumber;
    _page.call('goTo', [there.cfi, there.pageNumber]);
  }

  @override
  void startScrolling() => _isHeld = true;

  @override
  void scrollTo(double offset) {
    final here = place.value;
    if (here == null) return;
    final to = offset.clamp(0.0, 1.0);
    // The bar follows the hand at once, and the page as fast as it can.
    place.value = ReaderPlace(
      page: math.min(
        here.pageCount,
        (to * (1 - here.extent) * here.pageCount).floor() + 1,
      ),
      pageCount: here.pageCount,
      offset: to,
      extent: here.extent,
      isWholePage: false,
    );
    _page.call('scrollTo', [to]);
  }

  @override
  void stopScrolling() {
    _isHeld = false;
    if (place.value case final here?) _page.call('scrollTo', [here.offset]);
  }

  @override
  void scrollBy(double screens) => _turn(screens > 0 ? 'next' : 'prev');

  void _turn(String way) => _page.call('turn', [way]);

  // Keys, which reach the app here, or the page if that was pressed last.

  @override
  void focus() => _focus.requestFocus();

  /// The web view keeps the keyboard of Windows until it is told otherwise,
  /// even while the user writes in a field of the app.
  void _onFocusMoved() {
    final now = FocusManager.instance.primaryFocus;
    if (now == null || now == _focus || !now.ancestors.contains(_focus)) {
      _page.releaseKeyboard();
    }
  }

  KeyEventResult _onKeyEvent(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    return _onOwnKey(KeyPress.of(event.logicalKey))
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  void _onPress(KeyPress press) {
    if (!_onOwnKey(press)) onKey(press);
  }

  bool _onOwnKey(KeyPress press) {
    if (press.key == LogicalKeyboardKey.keyC &&
        (press.control || press.meta) &&
        target.value is SelectedWords) {
      unawaited(copySelection());
      return true;
    }
    if (press.control || press.alt || press.meta) return false;
    switch (press.key) {
      case LogicalKeyboardKey.pageDown:
        _turn('next');
      case LogicalKeyboardKey.pageUp:
        _turn('prev');
      case LogicalKeyboardKey.space:
        _turn(press.shift ? 'prev' : 'next');
      case LogicalKeyboardKey.arrowLeft:
        _turn('left');
      case LogicalKeyboardKey.arrowRight:
        _turn('right');
      case LogicalKeyboardKey.arrowUp:
        _turn('up');
      case LogicalKeyboardKey.arrowDown:
        _turn('down');
      case LogicalKeyboardKey.home:
        _page.call('scrollTo', [0]);
      case LogicalKeyboardKey.end:
        _page.call('scrollTo', [1]);
      default:
        return false;
    }
    return true;
  }

  // Text size. A page has no other size.

  static const _step = 1.1;

  @override
  void zoomIn() => _setText(text.value.copyWith(size: text.value.size * _step));

  @override
  void zoomOut() =>
      _setText(text.value.copyWith(size: text.value.size / _step));

  @override
  void showFullWidth() => _setText(text.value.copyWith(size: 1));

  @override
  void showWholePage() {}

  // Finding.

  @override
  void find(String text) {
    if (!_isOpen) {
      _firstWords = text;
      return;
    }
    final words = text.trim();
    // One way back, however many words are tried.
    if (words.isNotEmpty && !_isFinding) _remember();
    _isFinding = words.isNotEmpty;
    _waiting?.cancel();
    findState.value = FindState(isRunning: _isFinding);
    if (!_isFinding) return _page.call('find', ['']);
    // It starts once the typing pauses.
    _waiting = Timer(Motion.findRest, () => _page.call('find', [words]));
  }

  bool _isFinding = false;
  Timer? _waiting;

  @override
  void findNext() {
    if (findState.value.count > 0) _page.call('findNext');
  }

  @override
  void findPrevious() {
    if (findState.value.count > 0) _page.call('findPrevious');
  }

  // Selecting and marking.

  void _onSelected(Map<String, Object?> data) {
    final words = data['text'];
    if (words is! String || words.isEmpty) {
      if (target.value is SelectedWords) target.value = null;
      return;
    }
    _selected = words;
    _box.value = _boxOf(data['box']);
    target.value = SelectedWords([
      if (data case {'cfi': final String cfi})
        (
          text: words,
          anchor: EpubAnchor(
            cfi: cfi,
            prefix: '${data['prefix'] ?? ''}',
            suffix: '${data['suffix'] ?? ''}',
          ),
        ),
    ], canCopy: true);
  }

  @override
  bool get canCopy => true;

  @override
  Future<void> copySelection() =>
      Clipboard.setData(ClipboardData(text: _selected));

  @override
  void clearTarget() {
    if (_isOpen) _page.call('clearTarget');
    target.value = null;
  }

  List<Map<String, Object?>> _markList() => [
    for (final mark in _marks)
      if (mark.anchor case final EpubAnchor anchor)
        {
          'id': mark.id,
          'color': mark.colorName,
          'text': mark.text ?? '',
          'cfi': anchor.cfi,
          'prefix': anchor.prefix,
          'suffix': anchor.suffix,
        },
  ];

  @override
  void showMarks(List<Annotation> marks) {
    _marks = marks;
    if (target.value case PressedMark(:final id)
        when !marks.any((mark) => mark.id == id)) {
      target.value = null;
    }
    if (_isOpen) _page.call('showMarks', [_markList()]);
  }

  @override
  void goToMark(Annotation mark, {bool isPressed = true}) {
    if (_isOpen) return _page.call('goToMark', [mark.id, isPressed]);
    // The page can say where it is just before it says that it is ready.
    _firstMark = (mark, isPressed);
  }

  // Ink needs a page that keeps its shape.

  @override
  bool get canDraw => false;

  @override
  InkPage? inkPageAt(int index) => null;

  @override
  bool get isPenOut => false;

  @override
  set isPenOut(bool _) {}

  // Nothing draws here, so nobody asks for these.
  @override
  Pen pen = const Pen();

  @override
  bool isErasing = false;

  @override
  void dispose() {
    _isDisposed = true;
    FocusManager.instance.removeListener(_onFocusMoved);
    _patience?.cancel();
    _waiting?.cancel();
    _page.releaseKeyboard();
    if (_server case final server?) unawaited(server.close());
    _focus.dispose();
    for (final notifier in [
      place,
      problem,
      contents,
      currentEntry,
      backPage,
      findState,
      target,
      text,
      markPages,
      _address,
      _box,
    ]) {
      notifier.dispose();
    }
  }
}
