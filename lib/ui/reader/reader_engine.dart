import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/annotation.dart';
import '../../data/book_text.dart';
import '../../data/ink.dart';
import '../../data/reading_position.dart';
import '../../features/reading/contents_entry.dart';

/// Why a book is not on the screen.
enum ReaderProblem { needsPassword, unreadable }

/// Where the window is in the book.
@immutable
class ReaderPlace {
  const ReaderPlace({
    required this.page,
    required this.pageCount,
    required this.offset,
    required this.extent,
    required this.isWholePage,
  });

  /// Starts at 1.
  final int page;
  final int pageCount;

  /// How far the book is scrolled, from 0 at the start to 1 at the end.
  final double offset;

  /// The part of the book in the window, up to 1 when all of it is.
  final double extent;

  /// Zoomed out as far as it goes.
  final bool isWholePage;

  @override
  bool operator ==(Object other) =>
      other is ReaderPlace &&
      other.page == page &&
      other.pageCount == pageCount &&
      other.offset == offset &&
      other.extent == extent &&
      other.isWholePage == isWholePage;

  @override
  int get hashCode => Object.hash(page, pageCount, offset, extent, isWholePage);
}

/// How a search in the book is going.
@immutable
class FindState {
  const FindState({this.count = 0, this.current, this.isRunning = false});

  final int count;

  /// Starts at 1. Null until a match is shown.
  final int? current;
  final bool isRunning;
}

/// What the user is about to do something with.
@immutable
sealed class ReaderTarget {
  const ReaderTarget();
}

/// Words selected in the book.
class SelectedWords extends ReaderTarget {
  const SelectedWords(this.passages, {required this.canCopy});

  /// One for each page. Empty when so much is selected that it can only be
  /// copied.
  final List<Passage> passages;

  /// Some books forbid it.
  final bool canCopy;
}

/// An annotation that was pressed, or chosen in the list.
class PressedMark extends ReaderTarget {
  const PressedMark(this.id);

  final String id;

  @override
  bool operator ==(Object other) => other is PressedMark && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// A key pressed together with others, wherever it was pressed.
@immutable
class KeyPress {
  const KeyPress(
    this.key, {
    this.control = false,
    this.shift = false,
    this.alt = false,
    this.meta = false,
  });

  /// [key] with the others that are held now.
  factory KeyPress.of(LogicalKeyboardKey key) {
    final keyboard = HardwareKeyboard.instance;
    return KeyPress(
      key,
      control: keyboard.isControlPressed,
      shift: keyboard.isShiftPressed,
      alt: keyboard.isAltPressed,
      meta: keyboard.isMetaPressed,
    );
  }

  /// A key as a web page names it. Null for one that no shortcut uses.
  static KeyPress? tryParse(Map<String, Object?> data) {
    final name = data['key'];
    if (name is! String) return null;
    final key =
        _named[name] ??
        (name.length == 1
            ? LogicalKeyboardKey.findKeyByKeyId(
                name.toLowerCase().codeUnitAt(0),
              )
            : null);
    return key == null
        ? null
        : KeyPress(
            key,
            control: data['control'] == true,
            shift: data['shift'] == true,
            alt: data['alt'] == true,
            meta: data['meta'] == true,
          );
  }

  static const _named = {
    'Escape': LogicalKeyboardKey.escape,
    'Delete': LogicalKeyboardKey.delete,
    'Tab': LogicalKeyboardKey.tab,
    'Home': LogicalKeyboardKey.home,
    'End': LogicalKeyboardKey.end,
    'PageUp': LogicalKeyboardKey.pageUp,
    'PageDown': LogicalKeyboardKey.pageDown,
    'ArrowLeft': LogicalKeyboardKey.arrowLeft,
    'ArrowRight': LogicalKeyboardKey.arrowRight,
    'ArrowUp': LogicalKeyboardKey.arrowUp,
    'ArrowDown': LogicalKeyboardKey.arrowDown,
  };

  final LogicalKeyboardKey key;
  final bool control;
  final bool shift;
  final bool alt;
  final bool meta;

  bool matches(ShortcutActivator activator) =>
      activator is SingleActivator &&
      activator.trigger == key &&
      activator.control == control &&
      activator.shift == shift &&
      activator.alt == alt &&
      activator.meta == meta;
}

/// How a page is shaped: its height in widths before it is turned, and the
/// quarters it is turned clockwise.
typedef InkPage = ({double aspect, int quarters});

/// What the reader's screen needs from a book, whatever its format.
///
/// The screen, scroll bar and contents pane only know this. PDFs have one
/// engine, and EPUB, MOBI and AZW3 share the other.
abstract class ReaderEngine {
  /// Null until the book is on the screen.
  ValueListenable<ReaderPlace?> get place;
  ValueListenable<ReaderProblem?> get problem;

  /// Null while it is being read. Empty when the book has none.
  ValueListenable<List<ContentsEntry>?> get contents;

  /// The entry the user is reading in.
  ValueListenable<ContentsEntry?> get currentEntry;

  /// The page [goBack] returns to, or null when nothing was followed.
  ValueListenable<int?> get backPage;
  ValueListenable<FindState> get findState;

  /// What the row of words beside it is about, or null.
  ValueListenable<ReaderTarget?> get target;

  /// What to keep, so that the book opens here again.
  ReadingPosition? get position;

  /// The pages. [onTap] is a tap that hit neither a link nor an annotation and
  /// put nothing away. [menuFor] is the row of words beside a target, which the
  /// engine places clear of it.
  Widget buildView(
    BuildContext context, {
    required VoidCallback onTap,
    required Widget? Function(BuildContext context, ReaderTarget target)
    menuFor,
  });

  /// Draws [marks] on their pages, instead of those shown before.
  void showMarks(List<Annotation> marks);

  /// Goes to [mark] unless it is in sight, and makes it the target if
  /// [isPressed].
  void goToMark(Annotation mark, {bool isPressed = true});

  /// The page each annotation is on, where only the open book can tell. Null
  /// for one whose words are nowhere in the book.
  ValueListenable<Map<String, int?>> get markPages;

  /// How the text looks. Null for a book whose pages keep their own look.
  ValueListenable<BookText>? get text;
  void setText(BookText text);

  /// Whether the book has pages that the pen can write on.
  bool get canDraw;

  /// The shape of the page at [index], or null before the book is open.
  InkPage? inkPageAt(int index);

  /// Whether the pen draws. While it does, it neither selects nor follows links.
  bool get isPenOut;
  set isPenOut(bool value);

  /// What the pen writes with. A stroke being drawn keeps what it began with.
  abstract Pen pen;

  /// Whether the pen, or the mouse, takes away the strokes it touches.
  abstract bool isErasing;

  /// Whether the book lets its words be copied.
  bool get canCopy;

  /// Copies the selected words.
  Future<void> copySelection();

  /// Lets go of the target.
  void clearTarget();

  void focus();

  void goToEntry(ContentsEntry entry);
  void goToPage(int page);

  /// Returns to where a link, an entry or a page number was followed from.
  void goBack();

  /// Follow a scroll bar from [startScrolling] to [stopScrolling].
  void startScrolling();
  void scrollTo(double offset);
  void stopScrolling();

  /// Scrolls by [screens] windows, such as -1 for one window up.
  void scrollBy(double screens);

  /// Make the page larger or smaller, or only its text where that can change.
  void zoomIn();
  void zoomOut();
  void showFullWidth();
  void showWholePage();

  /// Looks for [text] from the current page on. Empty text ends the search.
  void find(String text);
  void findNext();
  void findPrevious();

  void dispose();
}
