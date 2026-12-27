import 'package:flutter/foundation.dart';

import '../../data/annotation.dart';
import '../../data/idea_graph.dart';
import '../../data/library_database.dart' show searchTerms;
import '../../data/note_shelves.dart';
import '../../data/note_text.dart';
import '../../data/zettel.dart';
import '../../data/zettel_repository.dart';
import '../export/linked_notes_export.dart';
import '../library/sort_key.dart';

/// What was taken out of a note, and the note as it was.
typedef Removal = ({String message, Zettel before});

/// The user's own notes, and everything the screens can do with them.
class NotesController extends ChangeNotifier {
  NotesController(this._repository);

  final ZettelRepository _repository;
  List<ZettelEntry>? _all;
  Map<String, ZettelEntry>? _byId;
  NoteShelves? _shelves;
  List<Project>? _projects;
  Zettel? _deleted;
  Removal? _removed;
  bool _hasFailed = false;
  bool _isClosed = false;

  /// The last changed first.
  List<ZettelEntry> get all =>
      _all ??= _isClosed ? const [] : _repository.all();

  ZettelEntry? entry(String id) =>
      (_byId ??= {for (final entry in all) entry.id: entry})[id];

  /// By name.
  List<Project> get projects => _projects ??= _isClosed
      ? const []
      : ([for (final it in _repository.projects()) (sortKey(it.title), it)]
              ..sort((a, b) {
                final byName = a.$1.compareTo(b.$1);
                return byName != 0 ? byName : a.$2.id.compareTo(b.$2.id);
              }))
            .map((entry) => entry.$2)
            .toList();

  /// The last change could not be written, such as on a full disk.
  bool get hasFailed => _hasFailed;

  /// What was deleted last, until it is brought back or another change is made.
  Zettel? get deleted => _deleted;

  /// What was taken out of a note or a theme last, for just as long.
  Removal? get removed => _removed;

  Zettel? byId(String id) => _isClosed ? null : _repository.byId(id);

  /// What [query] finds, or everything when it asks for nothing.
  List<ZettelEntry> search(String query) =>
      _isClosed ? const [] : _repository.search(query) ?? all;

  /// Whether [query] asks for anything.
  static bool isAsking(String query) => searchTerms(query) != null;

  /// How many notes match [query]. Zero when it asks for nothing.
  int countOf(String query) =>
      _isClosed ? 0 : _repository.search(query)?.length ?? 0;

  List<LinkedNote> linkedFrom(String id) =>
      _isClosed ? const [] : _repository.linkedFrom(id);
  List<LinkedNote> linkingTo(String id) =>
      _isClosed ? const [] : _repository.linkingTo(id);
  List<CitedPassage> cited(String id) =>
      _isClosed ? const [] : _repository.cited(id);
  Map<String, List<({String id, String title})>> citing(String bookId) =>
      _isClosed ? const {} : _repository.citing(bookId);

  /// Themes, their quotes and the notes around them.
  IdeaGraph ideas() => _isClosed
      ? IdeaGraph(notes: const [], passages: const {}, links: const [])
      : _repository.ideas();

  /// The notes by theme, by book and in sequence.
  NoteShelves get shelves => _shelves ??= NoteShelves(ideas(), all);

  /// Reads everything again when it is next asked for, such as after a book
  /// got another title.
  void forgetRead() => _all = _byId = _shelves = _projects = null;

  /// Highlights that may belong to a theme, the best first.
  List<Suggestion> suggestFor(String themeId) =>
      _isClosed ? const [] : _repository.suggestFor(themeId);

  /// Every note as a Markdown file.
  List<TextFile> asFiles() => _isClosed
      ? const []
      : linkedNotesAsFiles([
          for (final note in _repository.allInFull())
            (note: note, cited: _repository.cited(note.id)),
        ], bookLabel: _repository.bookLabel);

  /// The names to show while a note is being written.
  LinkNames names({String? except}) => LinkNames(
    titleOf: (id) => entry(id)?.title,
    find: (title) => _find(title, except: except)?.id,
  );

  ZettelEntry? _find(String title, {String? except}) {
    final wanted = title.trim().toLowerCase();
    return all
        .where(
          (it) =>
              it.id != except &&
              linkableTitle(it.title).toLowerCase() == wanted,
        )
        .firstOrNull;
  }

  /// The notes whose title has a word starting with each word of [query], those
  /// that start with it first. The last changed ones when it is empty.
  List<ZettelEntry> suggest(String query, {String? except, int most = 6}) {
    final wanted = query.trim().toLowerCase();
    final words = wanted.split(RegExp(r'\s+'));
    final (starting, others) = (<ZettelEntry>[], <ZettelEntry>[]);
    for (final it in all) {
      if (it.id == except) continue;
      final title = it.name.toLowerCase();
      if (title.startsWith(wanted)) {
        starting.add(it);
      } else if (words.every(
        (word) => title.startsWith(word) || title.contains(' $word'),
      )) {
        others.add(it);
      }
    }
    return [...starting, ...others].take(most).toList();
  }

  /// Whether a note with exactly this title exists.
  bool hasTitle(String title) => _find(title) != null;

  /// Null when it could not be written.
  Zettel? add({String title = '', String body = ''}) =>
      _write(() => _repository.add(title: title, body: body));

  /// A new note that cites [mark], named after its first words until the user
  /// gives it a better title. A theme is what the user named it, so it stays
  /// when the highlight goes.
  Zettel? addFrom(Annotation mark, {String title = '', bool isTheme = false}) =>
      _addFrom(
        Citation.of(annotationId: mark.id, bookId: mark.bookId),
        text: mark.text ?? '',
        title: title,
        isTheme: isTheme,
      );

  /// The same, from a passage in the graph.
  Zettel? addFromPassage(
    CitedPassage passage, {
    String title = '',
    bool isTheme = false,
  }) => _addFrom(
    _citationOf(passage),
    text: passage.text,
    title: title,
    isTheme: isTheme,
  );

  Zettel? _addFrom(
    Citation source, {
    required String text,
    required String title,
    required bool isTheme,
  }) => _write(
    () => _repository.add(
      title: title.isEmpty ? _firstWords(text) : title,
      tags: [if (isTheme) themeTag],
      source: source,
      isAutoCreated: !isTheme,
    ),
  );

  /// The note that was made from [mark], where longer thoughts on it are. The
  /// oldest one, or null when there is none.
  String? notepadOf(Annotation mark) {
    for (final note in citing(mark.bookId)[mark.id] ?? const []) {
      final own = byId(note.id);
      // Themes and projects gather passages.
      if (own == null || own.isTheme || own.isProject) continue;
      if (own.sources.first.annotationId == mark.id) return own.id;
    }
    return null;
  }

  static Citation _citationOf(CitedPassage passage) =>
      Citation.of(annotationId: passage.annotationId, bookId: passage.bookId);

  Zettel? addTheme(String title) =>
      _write(() => _repository.add(title: title, tags: const [themeTag]));

  /// A new project, which holds the book [bookId] if one is given.
  Zettel? addProject(String title, {String? bookId}) => _write(
    () => _repository.add(
      title: title,
      tags: const [projectTag],
      books: [?bookId],
    ),
  );

  /// Puts a book into the project [id], or takes it out. The book itself does
  /// not change.
  void setInProject(String id, String bookId, {required bool isIn}) => _write(
    () => isIn
        ? _repository.link(id, bookId, LinkRelation.related)
        : _repository.unlink(id, bookId),
  );

  static String _firstWords(String text) {
    const most = 8;
    final words = text.trim().split(RegExp(r'\s+'));
    return words
        .take(most)
        .join(' ')
        .replaceFirst(RegExp(r'[\s.,;:!?…-]+$'), '');
  }

  /// False when it could not be written. A note that is gone has nothing left
  /// to keep, so that counts as written.
  bool edit(String id, {String? title, String? body, List<String>? tags}) {
    if (_isClosed) return false;
    _write(() => _repository.edit(id, title: title, body: body, tags: tags));
    return !_hasFailed;
  }

  void relate(String id, String to, LinkRelation relation) =>
      _write(() => _repository.relate(id, to, relation));

  /// Links [id] to [to], which its text need not mention.
  void link(String id, String to, LinkRelation relation) =>
      _write(() => _repository.link(id, to, relation));

  /// Puts a note behind [id], which it continues: the note [next], or a new one
  /// called [title]. Returns its id.
  String? continueWith(String id, {String? next, String title = ''}) => _write(
    () => next == null
        ? _repository.add(title: title, continues: id).id
        : _repository.link(next, id, LinkRelation.extending)?.id,
  );

  void unlink(String id, String to) =>
      _remove(id, 'Link removed.', () => _repository.unlink(id, to));

  void uncite(String id, String annotationId) => _remove(
    id,
    'Quote removed from this theme.',
    () => _repository.uncite(id, annotationId),
  );

  void citePassage(String id, CitedPassage passage) =>
      _write(() => _repository.cite(id, _citationOf(passage)));

  void dismiss(String annotationId, {required String themeId}) =>
      _write<Object>(() {
        _repository.dismiss(annotationId, themeId: themeId);
        return null;
      });

  void _remove(String id, String message, Zettel? Function() change) {
    final before = byId(id);
    if (before == null) return;
    if (_write(change) == null) return;
    _removed = (message: message, before: before);
    notifyListeners();
  }

  void undoRemoval() {
    final before = _removed?.before;
    if (before == null) return;
    _write(() => _repository.restore(before));
  }

  bool cite(String id, Annotation mark) =>
      _write(
        () => _repository.cite(
          id,
          Citation.of(annotationId: mark.id, bookId: mark.bookId),
        ),
      ) !=
      null;

  Zettel? delete(String id) {
    final gone = _write(() => _repository.delete(id));
    if (gone != null) {
      _deleted = gone;
      notifyListeners();
    }
    return gone;
  }

  void undoDelete() {
    final gone = _deleted;
    if (gone == null) return;
    _write(() => _repository.restore(gone));
  }

  /// Nothing can be undone any more.
  void forgetDeleted() {
    if (_deleted == null && _removed == null) return;
    _deleted = null;
    _removed = null;
    notifyListeners();
  }

  /// The one of [ids] that nothing holds any more: see
  /// [ZettelRepository.isLeftOver].
  List<String> leftOver(Iterable<String> ids) => [
    if (!_isClosed)
      for (final id in ids)
        if (_repository.isLeftOver(id)) id,
  ];

  /// Something else, such as deleting a highlight, changed notes.
  void refresh() {
    forgetRead();
    notifyListeners();
  }

  T? _write<T>(T? Function() write) {
    if (_isClosed) return null;
    T? result;
    try {
      result = write();
      _hasFailed = false;
      _deleted = null;
      _removed = null;
    } on Exception {
      _hasFailed = true;
    }
    refresh();
    return result;
  }

  /// Nothing can be read or written from now on, because the library is
  /// closing.
  void close() => _isClosed = true;
}
