import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Turns the tokens into a theme with Material's own look switched off.
ThemeData appTheme(Brightness brightness) {
  final c = brightness == Brightness.light ? AppColors.light : AppColors.dark;
  return ThemeData(
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: c.accent,
      brightness: brightness,
      primary: c.accent,
      surface: c.paper,
      onSurface: c.ink,
    ),
    scaffoldBackgroundColor: c.paper,
    canvasColor: c.paper,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.ink,
      selectionColor: c.selection,
      selectionHandleColor: c.accent,
    ),
    extensions: [c],
  );
}
