import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../data/deep_link.dart';
import '../../data/formats/book_inspection.dart';
import '../../design/tokens.dart';
import '../../features/library/library_controller.dart';
import '../../features/library/library_words.dart';
import '../widgets/sheets.dart';
import '../widgets/word_button.dart';

/// One quiet line about the import, which never blocks the library.
class ImportNotice extends StatelessWidget {
  const ImportNotice({
    super.key,
    required this.report,
    required this.onStop,
    required this.onDismiss,
  });

  final ImportReport report;
  final VoidCallback onStop;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: Space.m,
    children: [
      Semantics(
        // Announce the outcome, not every file.
        liveRegion: !report.isRunning,
        child: Text(
          report.label,
          style: AppType.hint.copyWith(color: AppColors.of(context).inkSoft),
        ),
      ),
      if (report.isRunning)
        WordButton('stop', onPressed: onStop, minHeight: Targets.action)
      else ...[
        if (report.failures.isNotEmpty)
          WordButton(
            'see why',
            onPressed: () => _showFailures(context, report.failures),
            minHeight: Targets.action,
          ),
        WordButton('dismiss', onPressed: onDismiss, minHeight: Targets.action),
      ],
    ],
  );
}

/// A link to a book that is not here, and what became of it.
class LostLink {
  const LostLink(this.link, {this.file, this.isAdding = false, this.problem});

  final DeepLink link;

  /// Where the book is on this computer, if it is.
  final String? file;
  final bool isAdding;

  /// Why [file] could not be added.
  final BookProblem? problem;

  bool get canAdd => file != null && !isAdding && problem == null;

  String get label {
    if (file == null) {
      return 'That link leads to a book that is not in this library.';
    }
    final name = p.basename(file!);
    if (problem case final problem?) return '$name ${problem.words}.';
    return isAdding ? 'adding $name' : 'This book is not here yet: $name';
  }
}

/// One quiet line about a link, which never blocks the library.
class LostNotice extends StatelessWidget {
  const LostNotice({
    super.key,
    required this.lost,
    required this.onAdd,
    required this.onClose,
  });

  final LostLink lost;
  final VoidCallback onAdd;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: Space.m,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          lost.label,
          style: AppType.hint.copyWith(color: AppColors.of(context).inkSoft),
        ),
      ),
      if (lost.canAdd)
        WordButton('add and open', onPressed: onAdd, minHeight: Targets.action),
      WordButton('close', onPressed: onClose, minHeight: Targets.action),
    ],
  );
}

Future<void> _showFailures(
  BuildContext context,
  List<ImportFailure> failures,
) => showWordDialog(
  context,
  label: 'Files left out',
  builder: (context) {
    final colors = AppColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: ListView.separated(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            itemCount: failures.length,
            separatorBuilder: (_, _) => const SizedBox(height: Space.m),
            itemBuilder: (_, index) => Text.rich(
              TextSpan(
                text: failures[index].name,
                style: AppType.body.copyWith(color: colors.ink),
                children: [
                  TextSpan(
                    text: ' ${failures[index].problem.words}.',
                    style: AppType.bodyItalic.copyWith(color: colors.inkSoft),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: Space.l),
        WordButton(
          'close',
          onPressed: Navigator.of(context).pop,
          minHeight: Targets.action,
        ),
      ],
    );
  },
);

enum ImportSource { files, folder }

/// Asks whether to import files or a whole folder.
Future<ImportSource?> askImportSource(BuildContext context) => showWordDialog(
  context,
  label: 'Import',
  builder: (context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Your own files stay where they are. Scholion keeps a copy.',
        style: AppType.bodyItalic.copyWith(
          color: AppColors.of(context).inkSoft,
        ),
      ),
      const SizedBox(height: Space.l),
      Wrap(
        spacing: LibraryMetrics.actionGap,
        children: [
          for (final source in ImportSource.values)
            WordButton(
              source.name,
              onPressed: () => Navigator.of(context).pop(source),
              minHeight: Targets.action,
            ),
          WordButton(
            'cancel',
            onPressed: Navigator.of(context).pop,
            minHeight: Targets.action,
            color: AppColors.of(context).inkSoft,
          ),
        ],
      ),
    ],
  ),
);
