import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/reading_position.dart';
import '../../design/tokens.dart';
import '../../features/reading/contents_entry.dart';
import '../../features/reading/reading_session.dart';
import '../widgets/line_field.dart';
import '../widgets/sheets.dart';
import '../widgets/word_button.dart';
import 'ask_dialog.dart';
import 'contents_pane.dart';
import 'pdf/pdf_reader_engine.dart';
import 'reader_engine.dart';
import 'reader_scroll_bar.dart';

/// Opens an address in the system browser.
Future<void> openInBrowser(Uri address) async {
  try {
    await launchUrl(address, mode: LaunchMode.externalApplication);
  } on PlatformException {
    // Nothing on this device opens it.
  }
}

/// A book, and nothing else until the user moves the mouse, taps or uses the
/// keyboard. Then the title, a few words and the progress appear, and fade
/// again after a rest.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({
    super.key,
    required this.session,
    this.onOpenAddress = openInBrowser,
  });

  final ReadingSession session;
  final ValueChanged<Uri> onOpenAddress;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  late ReaderEngine _engine;
  late final AppLifecycleListener _lifecycle;

  bool _isAwake = true;
  bool _hasContents = false;
  bool _isFinding = false;
  bool _isBarHeld = false;
  bool _isOnWords = false;
  bool _hasWordFocus = false;
  int _passwordTries = 0;

  Timer? _rest;
  Timer? _saving;
  ReadingPosition? _saved;
  final _find = TextEditingController();
  final _findFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _openBook(widget.session.start);
    // The window may be closed from here, without this screen being told.
    _lifecycle = AppLifecycleListener(onInactive: _save, onHide: _save);
    _wake();
  }

  @override
  void dispose() {
    _save();
    _rest?.cancel();
    _lifecycle.dispose();
    _engine.dispose();
    _find.dispose();
    _findFocus.dispose();
    super.dispose();
  }

  void _openBook(ReadingPosition? start) {
    _passwordTries = 0;
    _engine = PdfReaderEngine(
      file: widget.session.file,
      start: start,
      askPassword: _askPassword,
      onOpenLink: _openAddress,
    );
    _engine.place.addListener(_onMoved);
  }

  void _tryAgain() {
    final failed = _engine;
    setState(() => _openBook(widget.session.start));
    failed.dispose();
  }

  Future<String?> _askPassword() async =>
      mounted ? askPassword(context, isRetry: _passwordTries++ > 0) : null;

  /// Books are untrusted, so only addresses for a browser or a letter open.
  void _openAddress(Uri address) {
    final full = address.hasScheme
        ? address
        : Uri.tryParse('https://$address') ?? address;
    if (const {'http', 'https', 'mailto'}.contains(full.scheme)) {
      widget.onOpenAddress(full);
    }
  }

  // Keeping the place.

  void _onMoved() => _saving ??= Timer(Motion.saveRest, _save);

  void _save() {
    _saving?.cancel();
    _saving = null;
    final position = _engine.position;
    if (position == null || identical(position, _saved)) return;
    _saved = position;
    try {
      widget.session.onMoved(position);
    } on Exception {
      // Such as a full disk. Losing the place must not disturb the reading.
    }
  }

  // Waking and resting.

  void _wake() {
    if (!_isAwake) setState(() => _isAwake = true);
    _rest?.cancel();
    _rest = Timer(Motion.readerRest, _onRested);
  }

  void _onRested() {
    final isNeeded =
        _isFinding ||
        _isBarHeld ||
        _isOnWords ||
        _hasWordFocus ||
        _engine.place.value == null ||
        MediaQuery.accessibleNavigationOf(context);
    if (isNeeded) return _wake();
    setState(() => _isAwake = false);
  }

  void _onTap() {
    if (_isAwake && !_isFinding) {
      _rest?.cancel();
      setState(() => _isAwake = false);
    } else {
      _wake();
    }
  }

  // What the words do.

  Future<void> _toggleContents({required bool isPhone}) async {
    if (!isPhone) return setState(() => _hasContents = !_hasContents);
    final chosen = await showPage<ContentsEntry>(
      context,
      label: 'Contents',
      builder: (context) => ListenableBuilder(
        listenable: Listenable.merge([_engine.contents, _engine.currentEntry]),
        builder: (context, _) => ContentsPane(
          entries: _engine.contents.value,
          current: _engine.currentEntry.value,
          onChosen: Navigator.of(context).pop,
        ),
      ),
    );
    if (chosen != null && mounted) _engine.goToEntry(chosen);
  }

  void _startFinding() {
    setState(() => _isFinding = true);
    _wake();
    _find.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _find.text.length,
    );
    _findFocus.requestFocus();
  }

  void _stopFinding() {
    if (!_isFinding) return;
    _find.clear();
    _engine
      ..find('')
      ..focus();
    setState(() => _isFinding = false);
    _wake();
  }

  Future<void> _askPage() async {
    final count = _engine.place.value?.pageCount;
    if (count == null) return;
    final page = await askPage(context, pageCount: count);
    if (page != null && mounted) _engine.goToPage(page);
  }

  Map<ShortcutActivator, VoidCallback> _shortcuts({required bool isPhone}) {
    final isApple = switch (defaultTargetPlatform) {
      TargetPlatform.iOS || TargetPlatform.macOS => true,
      _ => false,
    };
    SingleActivator command(LogicalKeyboardKey key) =>
        SingleActivator(key, control: !isApple, meta: isApple);
    return {
      command(LogicalKeyboardKey.keyF): _startFinding,
      command(LogicalKeyboardKey.keyG): _askPage,
      command(LogicalKeyboardKey.keyT): () => _toggleContents(isPhone: isPhone),
      command(LogicalKeyboardKey.digit0): _engine.showFullWidth,
      const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true):
          _engine.goBack,
      if (_isFinding)
        const SingleActivator(LogicalKeyboardKey.escape): _stopFinding,
    };
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = math.max(
        1,
        MediaQuery.textScalerOf(context).scale(AppType.body.fontSize!) /
            AppType.body.fontSize!,
      );
      final width = constraints.maxWidth / scale;
      final isPhone =
          width < LibraryMetrics.mediumFrom ||
          constraints.maxHeight < LibraryMetrics.minPaneHeight;
      final side = isPhone
          ? Space.l
          : width >= LibraryMetrics.roomyFrom
          ? LibraryMetrics.marginRoomy
          : Space.xl;
      return CallbackShortcuts(
        bindings: _shortcuts(isPhone: isPhone),
        child: Scaffold(
          // The find field is at the top, clear of any keyboard.
          resizeToAvoidBottomInset: false,
          body: SafeArea(
            child: MouseRegion(
              onHover: (_) => _wake(),
              child: ValueListenableBuilder(
                valueListenable: _engine.problem,
                builder: (context, problem, _) => problem == null
                    ? _reader(context, isPhone: isPhone, side: side)
                    : _problem(context, problem, side: side),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _reader(
    BuildContext context, {
    required bool isPhone,
    required double side,
  }) {
    final colors = AppColors.of(context);
    return Stack(
      children: [
        Positioned.fill(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_hasContents && !isPhone)
                SizedBox(
                  width: ReaderMetrics.contentsWidth,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(right: BorderSide(color: colors.line)),
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        // The titles line up with the word above them.
                        side - ReaderMetrics.contentsMark,
                        ReaderMetrics.headerHeight,
                        Space.xs,
                        ReaderMetrics.footerHeight,
                      ),
                      child: ListenableBuilder(
                        listenable: Listenable.merge([
                          _engine.contents,
                          _engine.currentEntry,
                        ]),
                        builder: (context, _) => ContentsPane(
                          entries: _engine.contents.value,
                          current: _engine.currentEntry.value,
                          onChosen: _engine.goToEntry,
                        ),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: KeyedSubtree(
                  key: ObjectKey(_engine),
                  child: _engine.buildView(context, onTap: _onTap),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: ReaderMetrics.headerHeight,
          bottom: ReaderMetrics.footerHeight,
          right: 0,
          width: ReaderMetrics.contentsWidth / 2,
          child: _Fading(
            isShown: _isAwake,
            child: ReaderScrollBar(
              engine: _engine,
              onHeld: (isHeld) {
                _isBarHeld = isHeld;
                _wake();
              },
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: _words(
            Container(
              constraints: BoxConstraints(
                minHeight: ReaderMetrics.headerHeight,
              ),
              padding: EdgeInsets.symmetric(
                horizontal: side,
                vertical: ReaderMetrics.headerPadding,
              ),
              alignment: Alignment.center,
              child: _isFinding
                  ? _findRow(context, isPhone: isPhone)
                  : _headerRow(context, isPhone: isPhone),
            ),
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: _words(
            Padding(
              padding: EdgeInsets.symmetric(horizontal: side),
              child: _footer(context, isPhone: isPhone),
            ),
          ),
        ),
      ],
    );
  }

  /// A strip of words on paper, which stays while the mouse or the keyboard
  /// is on it.
  Widget _words(Widget child) => _Fading(
    isShown: _isAwake,
    child: MouseRegion(
      onEnter: (_) => _isOnWords = true,
      onExit: (_) => _isOnWords = false,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (hasFocus) {
          _hasWordFocus = hasFocus;
          _wake();
        },
        child: ColoredBox(color: AppColors.of(context).paper, child: child),
      ),
    ),
  );

  Widget _headerRow(BuildContext context, {required bool isPhone}) {
    final colors = AppColors.of(context);
    final book = widget.session.book;
    final hasContents = _hasContents && !isPhone;
    final title = Text(
      [book.title, if (book.authors.isNotEmpty) book.authorLine].join(', '),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: AppType.author.copyWith(color: colors.inkSoft),
    );
    return SizedBox(
      height: Targets.action,
      child: NavigationToolbar(
        middleSpacing: Space.m,
        leading: WordButton(
          'library',
          onPressed: Navigator.of(context).pop,
          minHeight: Targets.action,
          color: colors.inkSoft,
        ),
        middle: title,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: isPhone ? Space.m : LibraryMetrics.actionGap,
          children: [
            WordButton(
              'contents',
              onPressed: () => _toggleContents(isPhone: isPhone),
              minHeight: Targets.action,
              color: hasContents ? colors.ink : colors.inkSoft,
              isUnderlined: hasContents,
              isSelected: isPhone ? null : hasContents,
            ),
            WordButton(
              'find',
              onPressed: _startFinding,
              minHeight: Targets.action,
              alignment: Alignment.centerRight,
              color: colors.inkSoft,
            ),
          ],
        ),
      ),
    );
  }

  Widget _findRow(BuildContext context, {required bool isPhone}) {
    final colors = AppColors.of(context);
    final field = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, shift: true):
            _engine.findPrevious,
      },
      child: LineField(
        controller: _find,
        focusNode: _findFocus,
        hint: 'find in this book',
        autofocus: true,
        onChanged: _engine.find,
        onSubmitted: () {
          _engine.findNext();
          _findFocus.requestFocus();
        },
      ),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      spacing: Space.m,
      children: [
        if (isPhone)
          Expanded(child: field)
        else
          SizedBox(width: ReaderMetrics.findWidth, child: field),
        ValueListenableBuilder(
          valueListenable: _engine.findState,
          builder: (context, found, _) => Row(
            mainAxisSize: MainAxisSize.min,
            spacing: Space.m,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(switch (found) {
                  FindState(:final count, :final current?) =>
                    '$current / $count',
                  FindState(count: 0, isRunning: false)
                      when _find.text.trim().isNotEmpty =>
                    'none',
                  _ => '',
                }, style: AppType.mono.copyWith(color: colors.inkFaint)),
              ),
              if (found.count > 0) ...[
                WordButton(
                  isPhone ? 'back' : 'previous',
                  onPressed: _engine.findPrevious,
                  minHeight: Targets.action,
                ),
                WordButton(
                  'next',
                  onPressed: _engine.findNext,
                  minHeight: Targets.action,
                ),
              ],
            ],
          ),
        ),
        WordButton('close', onPressed: _stopFinding, minHeight: Targets.action),
      ],
    );
  }

  Widget _footer(BuildContext context, {required bool isPhone}) {
    final colors = AppColors.of(context);
    final mono = AppType.mono.copyWith(color: colors.inkFaint);
    Widget word(String word, VoidCallback onPressed) => WordButton(
      word,
      onPressed: onPressed,
      minHeight: Targets.action,
      color: colors.inkSoft,
    );
    return ListenableBuilder(
      listenable: Listenable.merge([_engine.place, _engine.backPage]),
      builder: (context, _) {
        final place = _engine.place.value;
        final back = _engine.backPage.value;
        final part = place == null ? 0.0 : place.page / place.pageCount;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: colors.line,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: part,
                  child: Container(
                    height: LibraryMetrics.hairline,
                    color: colors.ink,
                  ),
                ),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: ReaderMetrics.footerHeight - LibraryMetrics.hairline,
              ),
              child: place == null
                  ? null
                  : Row(
                      spacing: LibraryMetrics.actionGap,
                      children: [
                        Expanded(
                          child: Row(
                            spacing: LibraryMetrics.actionGap,
                            children: [
                              Semantics(
                                hint: 'Go to page',
                                child: WordButton(
                                  '${place.page} / ${place.pageCount}',
                                  onPressed: _askPage,
                                  minHeight: Targets.action,
                                  style: AppType.mono,
                                  color: colors.inkFaint,
                                ),
                              ),
                              if (back != null)
                                Flexible(
                                  child: word(
                                    'back to page $back',
                                    _engine.goBack,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        // Fingers pinch instead.
                        if (!isPhone) ...[
                          word('smaller', _engine.zoomOut),
                          word('larger', _engine.zoomIn),
                          if (place.isWholePage)
                            word('full width', _engine.showFullWidth)
                          else
                            word('whole page', _engine.showWholePage),
                        ],
                        Text('${(part * 100).round()}%', style: mono),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _problem(
    BuildContext context,
    ReaderProblem problem, {
    required double side,
  }) => Padding(
    padding: EdgeInsets.symmetric(horizontal: side, vertical: Space.xl),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.m,
      children: [
        Text(
          switch (problem) {
            ReaderProblem.needsPassword => 'This book needs its password.',
            ReaderProblem.unreadable =>
              'This book could not be opened. Its file may be damaged or gone.',
          },
          style: AppType.bodyItalic.copyWith(
            color: AppColors.of(context).inkSoft,
          ),
        ),
        WordButton(
          'try again',
          onPressed: _tryAgain,
          minHeight: Targets.action,
        ),
        WordButton(
          'library',
          onPressed: Navigator.of(context).pop,
          minHeight: Targets.action,
        ),
      ],
    ),
  );
}

/// Fades its child. While hidden it lets every touch through, but a keyboard
/// or a screen reader still finds it.
class _Fading extends StatelessWidget {
  const _Fading({required this.isShown, required this.child});

  final bool isShown;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !isShown,
    child: AnimatedOpacity(
      opacity: isShown ? 1 : 0,
      alwaysIncludeSemantics: true,
      duration: Motion.fadeOf(context),
      child: child,
    ),
  );
}
