import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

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
    );
  }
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

  /// [fade], or nothing when the system asks for reduced motion.
  static Duration fadeOf(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : fade;
}
