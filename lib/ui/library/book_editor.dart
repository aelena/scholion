import 'package:material_ui/material_ui.dart';

import '../../data/book.dart';
import '../../design/tokens.dart';
import '../widgets/line_field.dart';
import '../widgets/sheets.dart';
import '../widgets/word_button.dart';

/// Lets the user correct [book]. Returns the saved book, or null when nothing
/// was saved. [onSave] may throw, and then the dialog stays open.
Future<Book?> showBookEditor(
  BuildContext context, {
  required Book book,
  required ValueChanged<Book> onSave,
}) => showWordDialog(
  context,
  label: 'Edit book',
  builder: (_) => _BookEditor(book: book, onSave: onSave),
);

class _BookEditor extends StatefulWidget {
  const _BookEditor({required this.book, required this.onSave});

  final Book book;
  final ValueChanged<Book> onSave;

  @override
  State<_BookEditor> createState() => _BookEditorState();
}

class _BookEditorState extends State<_BookEditor> {
  late final _title = TextEditingController(text: widget.book.title);
  late final _authors = TextEditingController(
    text: widget.book.authors.join('\n'),
  );
  late final _year = TextEditingController(text: '${widget.book.year ?? ''}');
  late final _series = TextEditingController(text: widget.book.series);
  late final _topics = TextEditingController(
    text: widget.book.topics.join(', '),
  );
  late final _tags = TextEditingController(text: widget.book.tags.join(', '));

  String? _titleError;
  String? _yearError;
  bool _hasFailed = false;

  @override
  void dispose() {
    for (final field in [_title, _authors, _year, _series, _topics, _tags]) {
      field.dispose();
    }
    super.dispose();
  }

  /// Trimmed, without blanks or repeats.
  static List<String> _split(TextEditingController field, String separator) => {
    for (final part in field.text.split(separator))
      if (part.trim().isNotEmpty) part.trim(),
  }.toList();

  void _save() {
    final title = _title.text.trim();
    final yearText = _year.text.trim();
    // Negative years are BC.
    final year = RegExp(r'^-?\d{1,4}$').hasMatch(yearText)
        ? int.parse(yearText)
        : null;
    setState(() {
      _hasFailed = false;
      _titleError = title.isEmpty ? 'A book needs a title.' : null;
      _yearError = yearText.isNotEmpty && year == null
          ? 'Write the year in digits, such as 1625.'
          : null;
    });
    if (_titleError != null || _yearError != null) return;

    final series = _series.text.trim();
    final edited = widget.book.withDetails(
      title: title,
      authors: _split(_authors, '\n'),
      year: year,
      series: series.isEmpty ? null : series,
      tags: _split(_tags, ','),
      topics: _split(_topics, ','),
    );
    try {
      widget.onSave(edited);
    } on Exception {
      setState(() => _hasFailed = true);
      return;
    }
    Navigator.of(context).pop(edited);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Flexible(
        child: SingleChildScrollView(
          child: Column(
            spacing: Space.m,
            children: [
              LineField(
                controller: _title,
                label: 'title',
                error: _titleError,
                onSubmitted: _save,
              ),
              LineField(
                controller: _authors,
                label: 'authors, one on each line',
                isMultiline: true,
              ),
              LineField(
                controller: _year,
                label: 'year',
                error: _yearError,
                onSubmitted: _save,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                ),
              ),
              LineField(
                controller: _series,
                label: 'series',
                onSubmitted: _save,
              ),
              LineField(
                controller: _topics,
                label: 'topics, with commas between',
                onSubmitted: _save,
              ),
              LineField(
                controller: _tags,
                label: 'tags, with commas between',
                onSubmitted: _save,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: Space.l),
      if (_hasFailed)
        Semantics(
          liveRegion: true,
          child: Text(
            'This could not be saved. The device may be full.',
            style: AppType.hint.copyWith(color: AppColors.of(context).accent),
          ),
        ),
      Wrap(
        spacing: LibraryMetrics.actionGap,
        children: [
          WordButton(
            'save',
            onPressed: _save,
            minHeight: Targets.action,
            isUnderlined: true,
          ),
          WordButton(
            'cancel',
            onPressed: Navigator.of(context).pop,
            minHeight: Targets.action,
          ),
        ],
      ),
    ],
  );
}
