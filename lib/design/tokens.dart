import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../data/annotation.dart' show HighlightColor;
import '../data/book_text.dart' show LineSpacing, LineWidth;
import '../data/ink.dart' show PenColor;

/// Every colour, type size and spacing in the app. Widgets use no literals.
///
/// Values come from docs/DESIGN.md and, where the two differ, from the
/// approved screens in docs/design/.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.paper,
    required this.ink,
    required this.inkSoft,
    required this.inkFaint,
    required this.line,
    required this.lineStrong,
    required this.accent,
    required this.wash,
    required this.selection,
    required this.dim,
    required this.link,
    required this.pageSelection,
    required this.found,
    required this.foundCurrent,
    required this.marks,
    required this.markWashes,
    required this.pens,
  });

  final Color paper;
  final Color ink;
  final Color inkSoft;

  /// The faintest colour allowed for text.
  final Color inkFaint;
  final Color line;
  final Color lineStrong;

  /// Only for the current selection, focus and errors that need action.
  final Color accent;

  /// The flat ochre behind quoted highlights in the interface.
  final Color wash;

  /// Behind selected text.
  final Color selection;

  /// Laid over the page behind a dialog.
  final Color dim;

  /// Laid over a link in a book while the mouse is on it.
  final Color link;

  /// Laid over selected text on a page, which [selection] would cover.
  final Color pageSelection;

  /// Behind the words that a search in a book found. Blended with the page, so
  /// the words stay as dark, or as light, as they were.
  final Color found;
  final Color foundCurrent;

  /// The highlight colours as circles to choose from.
  final MarkColors marks;

  /// The same as a wash over the words of a page, a little fainter, as on the
  /// approved screens. Light pages are darkened with [BlendMode.modulate]. In the dark it is translucent, so that it also shows
  /// on scanned pages, which stay light: see docs/decisions/m2-annotations.md.
  final MarkColors markWashes;

  /// What the pen writes with.
  final PenColors pens;

  static const light = AppColors(
    paper: Color(0xFFF7F6F3),
    ink: Color(0xFF1C1B19),
    inkSoft: Color(0xFF5C5A55),
    inkFaint: Color(0xFF6F6C66),
    line: Color(0xFFDDDCD8),
    lineStrong: Color(0xFF8A867E),
    accent: Color(0xFF8A4B2F),
    wash: Color(0xFFECD9A3),
    selection: Color(0xFFEAD2C5),
    dim: Color(0x661C1B19),
    link: Color(0x268A4B2F),
    pageSelection: Color(0x408A4B2F),
    found: Color(0xFFE3C77A),
    foundCurrent: Color(0xFFDCB3AA),
    marks: MarkColors(
      ochre: Color(0xFFE3C77A),
      sage: Color(0xFFB5C4A1),
      slate: Color(0xFFAEBCCB),
      rose: Color(0xFFDCB3AA),
    ),
    markWashes: MarkColors(
      ochre: Color(0xFFECD9A3),
      sage: Color(0xFFCCD6BE),
      slate: Color(0xFFC7D1DB),
      rose: Color(0xFFE7CAC4),
    ),
    pens: PenColors(
      ink: Color(0xFF2F4560),
      slate: Color(0xFF2C6FB0),
      sage: Color(0xFF47713A),
      ochre: Color(0xFF96610A),
      rose: Color(0xFFB03A3A),
    ),
  );

  static const dark = AppColors(
    paper: Color(0xFF1A1917),
    ink: Color(0xFFE8E6E1),
    inkSoft: Color(0xFFAAA69D),
    inkFaint: Color(0xFF8F8B82),
    line: Color(0xFF3A3835),
    lineStrong: Color(0xFF7E7D7B),
    accent: Color(0xFFD09A78),
    wash: Color(0xFF5E4C20),
    selection: Color(0xFF5A3A2B),
    dim: Color(0x990D0C0B),
    link: Color(0x33D09A78),
    pageSelection: Color(0x4DD09A78),
    found: Color(0xFF6B5522),
    foundCurrent: Color(0xFF633F38),
    marks: MarkColors(
      ochre: Color(0xFF6B5522),
      sage: Color(0xFF45543A),
      slate: Color(0xFF3B4A5A),
      rose: Color(0xFF633F38),
    ),
    markWashes: MarkColors(
      ochre: Color(0x56E4AF33),
      sage: Color(0x5686AC6F),
      slate: Color(0x566D94BF),
      rose: Color(0x56D07869),
    ),
    pens: PenColors(
      ink: Color(0xFFA9BDD6),
      slate: Color(0xFF6FB1F2),
      sage: Color(0xFF9CC688),
      ochre: Color(0xFFE0B354),
      rose: Color(0xFFF08F86),
    ),
  );

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>()!;

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      paper: mix(paper, other.paper),
      ink: mix(ink, other.ink),
      inkSoft: mix(inkSoft, other.inkSoft),
      inkFaint: mix(inkFaint, other.inkFaint),
      line: mix(line, other.line),
      lineStrong: mix(lineStrong, other.lineStrong),
      accent: mix(accent, other.accent),
      wash: mix(wash, other.wash),
      selection: mix(selection, other.selection),
      dim: mix(dim, other.dim),
      link: mix(link, other.link),
      pageSelection: mix(pageSelection, other.pageSelection),
      found: mix(found, other.found),
      foundCurrent: mix(foundCurrent, other.foundCurrent),
      marks: marks._mix(other.marks, t),
      markWashes: markWashes._mix(other.markWashes, t),
      pens: pens._mix(other.pens, t),
    );
  }
}

/// What the pen writes with. Deeper than the highlights of the same name, so
/// that thin lines can be read.
class PenColors {
  const PenColors({
    required this.ink,
    required this.slate,
    required this.sage,
    required this.ochre,
    required this.rose,
  });

  final Color ink;
  final Color slate;
  final Color sage;
  final Color ochre;
  final Color rose;

  Color of(PenColor color) => switch (color) {
    PenColor.ink => ink,
    PenColor.slate => slate,
    PenColor.sage => sage,
    PenColor.ochre => ochre,
    PenColor.rose => rose,
  };

  PenColors _mix(PenColors other, double t) => PenColors(
    ink: Color.lerp(ink, other.ink, t)!,
    slate: Color.lerp(slate, other.slate, t)!,
    sage: Color.lerp(sage, other.sage, t)!,
    ochre: Color.lerp(ochre, other.ochre, t)!,
    rose: Color.lerp(rose, other.rose, t)!,
  );
}

/// One colour for each name a highlight can have.
@immutable
class MarkColors {
  const MarkColors({
    required this.ochre,
    required this.sage,
    required this.slate,
    required this.rose,
  });

  final Color ochre;
  final Color sage;
  final Color slate;
  final Color rose;

  Color of(HighlightColor color) => switch (color) {
    HighlightColor.ochre => ochre,
    HighlightColor.sage => sage,
    HighlightColor.slate => slate,
    HighlightColor.rose => rose,
  };

  MarkColors _mix(MarkColors other, double t) => MarkColors(
    ochre: Color.lerp(ochre, other.ochre, t)!,
    sage: Color.lerp(sage, other.sage, t)!,
    slate: Color.lerp(slate, other.slate, t)!,
    rose: Color.lerp(rose, other.rose, t)!,
  );
}

/// Type styles without colour. Add one with `copyWith(color: ...)`.
///
/// Each sets its letter spacing, because Material's default would otherwise
/// widen the text and break ligatures.
abstract final class AppType {
  static const _display = 'Cormorant Garamond';
  static const _text = 'EB Garamond';
  static const _mono = 'IBM Plex Mono';

  /// Uppercase is for screen titles only. The caller supplies uppercase text.
  static const screenTitle = TextStyle(
    fontFamily: _display,
    fontSize: 32,
    height: 1.1,
    letterSpacing: 32 * 0.12,
    leadingDistribution: TextLeadingDistribution.even,
  );
  static const screenTitlePhone = TextStyle(
    fontFamily: _display,
    fontSize: 28,
    height: 1.1,
    letterSpacing: 28 * 0.12,
    leadingDistribution: TextLeadingDistribution.even,
  );
  static const bookTitle = TextStyle(
    fontFamily: _display,
    fontWeight: FontWeight.w500,
    fontSize: 23,
    height: 1.2,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );
  static const detailTitle = TextStyle(
    fontFamily: _display,
    fontSize: 34,
    height: 1.1,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );
  static const noteTitle = TextStyle(
    fontFamily: _display,
    fontSize: 44,
    height: 1.08,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The user's own notes, which are read like a page.
  static const noteBody = TextStyle(
    fontFamily: _text,
    fontSize: 19,
    height: 1.6,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );
  static const noteCode = TextStyle(
    fontFamily: _mono,
    fontSize: 15,
    height: 1.6,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Markup that has to stay in a text but is not to be seen.
  static const hiddenMark = TextStyle(fontSize: 0.01, letterSpacing: 0);
  static const body = TextStyle(
    fontFamily: _text,
    fontSize: 17,
    height: 1.5,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );
  static const bodyItalic = TextStyle(
    fontFamily: _text,
    fontStyle: FontStyle.italic,
    fontSize: 17,
    height: 1.5,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );
  static const author = TextStyle(
    fontFamily: _text,
    fontStyle: FontStyle.italic,
    fontSize: 16,
    height: 1.5,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );
  static const hint = TextStyle(
    fontFamily: _text,
    fontStyle: FontStyle.italic,
    fontSize: 15,
    height: 1.5,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Where a quoted passage is, below it.
  static const place = TextStyle(
    fontFamily: _text,
    fontSize: 15,
    height: 1.5,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The first words of a quote in the graph.
  static const graphQuote = TextStyle(
    fontFamily: _text,
    fontSize: 16,
    height: 1.4,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );
  static const action = TextStyle(
    fontFamily: _text,
    fontWeight: FontWeight.w500,
    fontSize: 16,
    height: 1.5,
    letterSpacing: 16 * 0.06,
    leadingDistribution: TextLeadingDistribution.even,
  );
  static const mono = TextStyle(
    fontFamily: _mono,
    fontSize: 12,
    height: 1.5,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );
}

/// Spacing steps. When unsure, use the larger.
abstract final class Space {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 16;
  static const double l = 24;
  static const double xl = 40;
  static const double xxl = 64;
}

/// Measurements read from the approved library screens.
abstract final class LibraryMetrics {
  static const double hairline = 1;

  /// Width from which filters, list and details stand side by side.
  static const double wideFrom = 1000;

  /// Width from which details stand beside the list; below it, the phone.
  static const double mediumFrom = 700;

  /// Windows shorter than this use the phone layout, whatever their width.
  static const double minPaneHeight = 480;

  /// Width from which the wide layout has its full margins and gaps.
  static const double roomyFrom = 1200;

  static const double marginRoomy = 56;
  static const double marginTop = 40;
  static const double marginBottom = 32;
  static const double sectionGap = 48;
  static const double headerGap = 32;
  static const double filterWidth = 148;
  static const double filterGroupGap = 32;
  static const double detailWidth = 300;
  static const double searchWidth = 280;
  static const double searchWidthMedium = 200;
  static const double actionGap = 28;
  static const double rowMinHeight = 68;
  static const double rowPadding = 10;
  static const double yearWidth = 40;

  static const double phoneTop = 56;
  static const double phoneBottom = 20;
  static const double phoneRowPadding = 14;
  static const double phoneRowGap = 2;

  static const double focusOffset = 4;

  static const double dialogWidth = 480;

  /// How many words a group of filters shows before `more`.
  static const int filterWords = 12;
}

/// Measurements of the reader, from the approved reader screens.
abstract final class ReaderMetrics {
  /// The widest a page is drawn before the reader zooms in.
  static const double pageWidth = 780;

  /// Kept clear above and below the pages, for the words that come and go.
  static double get headerHeight => Targets.action + 2 * headerPadding;
  static const double footerHeight = 72;
  static const double headerPadding = 16;
  static const double footerGap = 10;
  static const double pageGap = 24;

  static const double contentsWidth = 320;
  static const double contentsIndent = 16;

  /// Room for the word that opens the entries below one.
  static const double contentsMark = 24;

  /// The scroll bar is drawn thin, and can be grabbed over a wider strip.
  static const double scrollBarWidth = 6;
  static const double scrollBarWidthActive = 10;
  static const double scrollBarMargin = 4;
  static const double scrollBarMinLength = 48;
  static const double _scrollBarGrab = 24;
  static double get scrollBarGrab =>
      Targets._isTouch ? Targets._touch : _scrollBarGrab;

  static const double findWidth = 280;

  static const double notesWidth = 300;

  /// Kept free for the page when contents and notes are both open.
  static const double minPageWidth = 520;

  /// How far a highlight reaches beyond the letters, in line heights.
  static const double markRoom = 0.1;
  static const double notesGap = 28;
  static const double notesLineGap = 6;

  /// Lines of a quoted passage in the list of notes.
  static const int quoteLines = 3;

  /// The tallest that ink is shown in the list.
  static const double inkHeight = 64;

  /// The row of words beside a selection.
  static const double menuPaddingWide = 20;
  static const double menuPadding = 12;
  static const double menuPaddingVertical = 5;
  static const double menuGap = 22;

  /// Fingers need room for the handles of the selection.
  static double get menuDistance => Targets._isTouch ? Space.l : Space.s;
  static const double swatch = 16;
  static double get swatchTarget => Targets._isTouch ? Targets._touch : 32;
  static const double swatchRing = 3;
  static const double handleTarget = 40;

  /// The slider for the width of the pen, and the strip a finger can hold.
  static const double penSliderWidth = 140;
  static double get penSliderHeight => Targets.action;

  /// Below this, the pen's row has no words for the zoom.
  static const double penAndZoomWidth = 1080;

  /// The footer of a phone with the pen's two rows.
  static double get penFooterPhone => 2 * Targets.action + 2 * Space.xs;

  static const double sheetPadding = 28;
  static const double sheetGap = 14;
}

/// The text of e-books, before the user changes it. Like the user's own notes,
/// which are read in the same way.
abstract final class EbookMetrics {
  static const double textSize = 19;

  static double lineHeight(LineSpacing spacing) => switch (spacing) {
    LineSpacing.close => 1.3,
    LineSpacing.normal => 1.5,
    LineSpacing.open => 1.8,
  };

  /// In text sizes, so that a line keeps its letters when they grow. The normal
  /// one holds about 75 of them.
  static double lineWidth(LineWidth width) => switch (width) {
    LineWidth.narrow => 28,
    LineWidth.normal => 36,
    LineWidth.wide => 46,
  };

  /// The words that change it, above the footer.
  static const double panelWidth = 380;
  static const double panelLabel = 72;
}

/// Measurements of the notes, from the approved notes screen.
abstract final class NoteMetrics {
  /// About 65 letters.
  static const double columnWidth = 560;
  static const double headerPadding = 16;
  static const double top = 40;
  static const double bottom = 48;
  static const double gap = 28;
  static const double sectionPadding = 24;
  static const double sectionGap = 6;
  static const double indent = 24;

  /// How many steps a sequence of notes goes in, at most.
  static const int deepestIndent = 6;

  /// Room to write in, before anything is written.
  static const int emptyLines = 3;

  /// The same in a notepad.
  static const int notepadLines = 12;

  /// Between the words that format a text.
  static const double formatGap = 16;

  /// The list of notes that a link can go to.
  static const double suggestionsWidth = 320;
  static const double suggestionsPadding = 12;
  static const double suggestionRow = 36;
  static double get suggestionTarget =>
      Targets._isTouch ? Targets._touch : suggestionRow;
  static const double chooserHeight = 320;

  /// A note beside its book: half of the window, or less when that is more
  /// than the column needs.
  static double besideWidth(double window, double side) =>
      math.min(window / 2, columnWidth + side + Space.xl);
}

/// Measurements of the graph of ideas, from its approved screens.
abstract final class GraphMetrics {
  static const double panelWidth = 340;
  static const double panelPadding = 40;

  /// How much of a phone the details below the graph take at most.
  static const double sheetShare = 0.5;

  /// From one theme to the next, and around each.
  static const cell = Size(480, 370);
  static const cellPhone = Size(180, 200);
  static const double ring = 78;
  static const double ringPhone = 38;
  static const focusRing = Size(320, 215);
  static const focusRingPhone = Size(110, 105);
  static const double reach = 150;
  static const double reachPhone = 62;
  static const double gap = 12;
  static const double gapPhone = 7;
  static const double lineGap = 10;
  static const double lineGapPhone = 3;

  /// Between a line and the word on it.
  static const double wordGap = 5;
  static const double margin = 24;

  /// About the shape of the space it stands in.
  static const double aspect = 1.25;
  static const double aspectPhone = 0.9;

  static const double themeWidth = 260;
  static const double themeWidthPhone = 150;
  static const double quoteWidth = 172;
  static const double noteWidth = 156;

  static const double dot = 8;
  static const double joint = 12;
  static const double circle = 12;
  static const double arrow = 8;
  static const double arrowGap = 14;
  static const double dash = 7;
  static const double dashGap = 5;
  static const double dotted = 1;
  static const double dottedGap = 6;

  /// How near to a dot a press still counts.
  static double get dotTarget => Targets._isTouch ? Targets._touch / 2 : 14;

  /// The smallest the graph starts at. A larger one is moved around in.
  static const double startScale = 0.55;
  static const double startScalePhone = 0.85;
  static const double maxScale = 2.5;

  static const double listIndent = 24;
}

/// Heights of anything that can be pressed.
abstract final class Targets {
  static const double _touch = 48;

  static bool get _isTouch => switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => true,
    _ => false,
  };

  /// A word in a vertical list. The drawn 36 is for a mouse; fingers get 48.
  static double get listWord => _isTouch ? _touch : 36;

  /// Short words get extra width for fingers.
  static double get minWidth => _isTouch ? _touch : 0;

  /// A word standing on its own, such as `import`.
  static double get action => _isTouch ? _touch : 44;
}

abstract final class Motion {
  static const fade = Duration(milliseconds: 200);

  /// How long the reader's words stay after the last movement.
  static const readerRest = Duration(seconds: 3);

  /// How long typing pauses before an e-book is searched.
  static const findRest = Duration(milliseconds: 300);

  /// How long the reader waits before it keeps the place it moved to.
  static const saveRest = Duration(seconds: 1);

  /// How long a deletion can be undone from the line that reports it.
  static const undoRest = Duration(seconds: 10);

  /// [fade], or nothing when the system asks for reduced motion.
  static Duration fadeOf(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : fade;
}
