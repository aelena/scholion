import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import 'word_button.dart';

/// Fades in a full-screen page that ends with the word `close`, because an
/// iPad has no back button.
Future<T?> showPage<T>(
  BuildContext context, {
  required String label,
  required WidgetBuilder builder,
}) => Navigator.of(context).push(
  fadeRoute(
    context,
    (context) => Scaffold(
      body: SafeArea(
        minimum: const EdgeInsets.fromLTRB(
          Space.l,
          LibraryMetrics.phoneTop,
          Space.l,
          LibraryMetrics.phoneBottom,
        ),
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          namesRoute: true,
          label: label,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Builder(builder: builder)),
              WordButton(
                'close',
                onPressed: Navigator.of(context).pop,
                minHeight: Targets.action,
              ),
            ],
          ),
        ),
      ),
    ),
  ),
);

/// A screen that fades in and out.
Route<T> fadeRoute<T>(BuildContext context, WidgetBuilder builder) {
  final fade = Motion.fadeOf(context);
  return PageRouteBuilder<T>(
    transitionDuration: fade,
    reverseTransitionDuration: fade,
    transitionsBuilder: _fade,
    pageBuilder: (context, _, _) => builder(context),
  );
}

/// Fades in a dialog: paper with a thin border over the dimmed page. On a
/// phone it fills the screen. Pressing outside does not close it, so a slip
/// never loses what was typed.
Future<T?> showWordDialog<T>(
  BuildContext context, {
  required String label,
  required WidgetBuilder builder,
}) {
  final colors = AppColors.of(context);
  return showGeneralDialog<T>(
    context: context,
    barrierColor: colors.dim,
    transitionDuration: Motion.fadeOf(context),
    transitionBuilder: _fade,
    pageBuilder: (context, _, _) => LayoutBuilder(
      builder: (context, constraints) {
        final isPhone = constraints.maxWidth < LibraryMetrics.mediumFrom;
        final body = Material(
          color: colors.paper,
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            namesRoute: true,
            label: label,
            child: Padding(
              padding: isPhone
                  ? const EdgeInsets.symmetric(horizontal: Space.l)
                  : const EdgeInsets.all(Space.xl),
              child: Builder(builder: builder),
            ),
          ),
        );
        return Padding(
          // Above the on-screen keyboard.
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: isPhone
              ? ColoredBox(
                  color: colors.paper,
                  child: SafeArea(
                    minimum: const EdgeInsets.symmetric(vertical: Space.l),
                    child: SizedBox.expand(child: body),
                  ),
                )
              : SafeArea(
                  minimum: const EdgeInsets.all(Space.l),
                  child: Center(
                    child: DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: BoxDecoration(
                        border: Border.all(color: colors.lineStrong),
                      ),
                      child: SizedBox(
                        width: LibraryMetrics.dialogWidth,
                        child: body,
                      ),
                    ),
                  ),
                ),
        );
      },
    ),
  );
}

Widget _fade(
  BuildContext context,
  Animation<double> animation,
  Animation<double> _,
  Widget child,
) => FadeTransition(opacity: animation, child: child);
