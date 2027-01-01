import 'book_files.dart';

/// A link that opens a book, and shows a highlight or a place in it:
/// `scholion://open?book={book_id}&ann={annotation_id}`, or with `&page={number}`
/// for a page of a PDF, counted from 1, or `&find={words}` for the place in an
/// e-book where these words are. `&file={path}` says where on this computer the
/// book is, in case the library does not have it.
class DeepLink {
  const DeepLink({
    required this.bookId,
    this.annotationId,
    this.page,
    this.words,
    this.file,
  });

  /// Null for anything else. Links come from outside the app, so only ids that
  /// look like ids are let through.
  static DeepLink? tryParse(Uri link) {
    if (link.scheme != scheme || link.host != 'open') return null;
    final Map<String, String> values;
    try {
      values = link.queryParameters;
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
    final (book, annotation) = (values['book'], values['ann']);
    final page = values['page'] ?? '';
    final file = values['file'] ?? '';
    final words = (values['find'] ?? '').replaceAll(_blanks, ' ').trim();
    if (book == null || !_bookId.hasMatch(book)) return null;
    return DeepLink(
      bookId: book,
      annotationId: annotation != null && _annotationId.hasMatch(annotation)
          ? annotation
          : null,
      page: _page.hasMatch(page) ? int.parse(page) : null,
      words: words.isEmpty || words.length > _mostWords ? null : words,
      file: _file.hasMatch(file) && hasBookName(file) ? file : null,
    );
  }

  static const scheme = 'scholion';
  static final _bookId = RegExp(r'^bk_[a-z2-7]{26}$');
  static final _annotationId = RegExp(r'^ann_[0-9A-HJKMNP-TV-Z]{26}$');

  static final _page = RegExp(r'^[1-9][0-9]{0,5}$');
  static final _blanks = RegExp(r'[\s\x00-\x1f\x7f]+');

  /// A whole path on this computer. One that starts with two strokes leads to
  /// another computer, and Windows would sign in there with the user's name.
  static final _file = RegExp(
    r'^(?:[A-Za-z]:[\\/]|/)(?![\\/])[^\x00-\x1f\x7f]{1,1000}$',
  );

  /// More than a sentence is no longer a way to find it.
  static const _mostWords = 200;

  final String bookId;
  final String? annotationId;
  final int? page;
  final String? words;
  final String? file;

  @override
  String toString() =>
      '$scheme://open?book=$bookId'
      '${annotationId == null ? '' : '&ann=$annotationId'}'
      '${page == null ? '' : '&page=$page'}'
      '${words == null ? '' : '&find=${Uri.encodeComponent(words!)}'}'
      '${file == null ? '' : '&file=${Uri.encodeComponent(file!)}'}';
}
