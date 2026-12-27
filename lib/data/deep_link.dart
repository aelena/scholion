/// A link that opens a book, and shows a highlight in it:
/// `scholion://open?book={book_id}&ann={annotation_id}`.
class DeepLink {
  const DeepLink({required this.bookId, this.annotationId});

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
    if (book == null || !_bookId.hasMatch(book)) return null;
    return DeepLink(
      bookId: book,
      annotationId: annotation != null && _annotationId.hasMatch(annotation)
          ? annotation
          : null,
    );
  }

  static const scheme = 'scholion';
  static final _bookId = RegExp(r'^bk_[a-z2-7]{26}$');
  static final _annotationId = RegExp(r'^ann_[0-9A-HJKMNP-TV-Z]{26}$');

  final String bookId;
  final String? annotationId;

  @override
  String toString() =>
      '$scheme://open?book=$bookId'
      '${annotationId == null ? '' : '&ann=$annotationId'}';
}
