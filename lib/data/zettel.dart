import 'dart:convert';

/// How one note stands to another it links to.
enum LinkRelation {
  related('related', 'related'),
  supports('supports', 'supports'),
  contradicts('contradicts', 'contradicts'),
  // `extends` is a word of the language.
  extending('extends', 'extends'),
  exampleOf('example_of', 'example of');

  const LinkRelation(this.key, this.label);

  /// Its name in the synced file and in the database.
  final String key;
  final String label;

  /// Between the names of the two notes, as in `Habit is related to Attention`.
  String get verb => switch (this) {
    related => 'is related to',
    exampleOf => 'is an example of',
    _ => label,
  };

  /// One that a newer version added counts as [related] here.
  static LinkRelation of(Object? key) => values.firstWhere(
    (relation) => relation.key == key,
    orElse: () => related,
  );
}

/// A highlight that a note cites.
class Citation {
  const Citation(this.json);

  Citation.of({required String annotationId, required String bookId})
    : json = {'annotation_id': annotationId, 'book_id': bookId};

  /// As it came, so that fields of a newer version are not lost.
  final Map<String, Object?> json;

  String? get annotationId => _text(json['annotation_id']);
}

/// A link from one note to another, or from a project to a book.
class NoteLink {
  const NoteLink(this.json);

  NoteLink.of(String to, LinkRelation relation)
    : json = {'to': to, 'relation': relation.key};

  /// As it came, so that fields of a newer version are not lost.
  final Map<String, Object?> json;

  String? get to => _text(json['to']);
  LinkRelation get relation => LinkRelation.of(json['relation']);

  NoteLink withRelation(LinkRelation relation) =>
      NoteLink({...json, 'relation': relation.key});
}

String? _text(Object? value) => value is String ? value : null;

/// The tag that makes a note a theme, which gathers quotes in the graph of
/// ideas: see docs/decisions/graph-of-ideas.md.
const themeTag = 'theme';

/// Whether [tags] make a note a theme, however the user wrote the word.
bool isThemeTagged(Iterable<String> tags) => _hasTag(tags, themeTag);

/// The tag that makes a note a project, which holds books: see
/// docs/decisions/projects.md.
const projectTag = 'project';

bool isProjectTagged(Iterable<String> tags) => _hasTag(tags, projectTag);

bool _hasTag(Iterable<String> tags, String wanted) =>
    tags.any((tag) => tag.trim().toLowerCase() == wanted);

/// Books that the user works with together. Its page is the note [id].
class Project {
  const Project({required this.id, required this.title, this.books = const []});

  final String id;

  /// Empty when the user gave it none.
  final String title;

  /// The ids of its books, in the order they were added. Some may not be known
  /// on this device yet.
  final List<String> books;
}

/// A permanent note of the user's own. The screens call it a note; the code
/// says zettel where a note on a highlight could be meant instead. Field names
/// follow docs/schema.
class Zettel {
  const Zettel({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    this.tags = const [],
    this.sources = const [],
    this.links = const [],
    this.isAutoCreated = false,
    this.needsReview = false,
    this.extraJson,
  });

  final String id;
  final String title;

  /// Markdown, with links to other notes as `[[z_…|Title]]`: see
  /// docs/decisions/m4-notes.md.
  final String body;
  final List<String> tags;
  final List<Citation> sources;
  final List<NoteLink> links;

  /// Made from a highlight in one step, and not touched by the user since.
  final bool isAutoCreated;
  final bool needsReview;
  final String createdAt;
  final String? extraJson;

  bool get isTheme => isThemeTagged(tags);
  bool get isProject => isProjectTagged(tags);

  /// The ids of the books it holds, in the order they were added.
  List<String> get books => [
    for (final link in links)
      if (link.to case final to? when isBookId(to)) to,
  ];

  Zettel copyWith({
    String? title,
    String? body,
    List<String>? tags,
    List<Citation>? sources,
    List<NoteLink>? links,
    bool? isAutoCreated,
  }) => Zettel(
    id: id,
    title: title ?? this.title,
    body: body ?? this.body,
    tags: tags ?? this.tags,
    sources: sources ?? this.sources,
    links: links ?? this.links,
    isAutoCreated: isAutoCreated ?? this.isAutoCreated,
    needsReview: needsReview,
    createdAt: createdAt,
    extraJson: extraJson,
  );
}

/// Whether a link goes to a book. The ids of notes start with `z_`.
bool isBookId(String id) => id.startsWith('bk_');

/// The maps in a JSON list. Anything else in it is skipped.
List<Map<String, Object?>> mapsIn(String json) => [
  for (final item in jsonDecode(json) as List)
    if (item is Map<String, Object?>) item,
];
