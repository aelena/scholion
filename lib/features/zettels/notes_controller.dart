import 'package:flutter/foundation.dart';

import '../../data/annotation.dart';
import '../../data/note_text.dart';
import '../../data/zettel.dart';
import '../../data/zettel_repository.dart';
import '../export/linked_notes_export.dart';

/// The user's own notes, and everything the screens can do with them.
class NotesController extends ChangeNotifier {
  NotesController(this._repository);

  final ZettelRepository _repository;
  List<ZettelEntry>? _all;
  Map<String, ZettelEntry>? _byId;
  Zettel? _deleted;
  bool _hasFailed = false;
  bool _isClosed = false;

  /// The last changed first.
  List<ZettelEntry> get all =>
      _all ??= _isClosed ? const [] : _repository.all();

  ZettelEntry? entry(String id) =>
      (_byId ??= {for (final entry in all) entry.id: entry})[id];

  /// The last change could not be written, such as on a full disk.
  bool get hasFailed => _hasFailed;

  /// What was deleted last, until it is brought back or another change is made.
  Zettel? get deleted => _deleted;

  Zettel? byId(String id) => _isClosed ? null : _repository.byId(id);

  /// What [query] finds, or everything when it asks for nothing.
  List<ZettelEntry> search(String query) =>
      _isClosed ? const [] : _repository.search(query) ?? all;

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

  /// Every note as a Markdown file.
  List<TextFile> asFiles() => _isClosed
      ? const []
      : linkedNotesAsFiles([
          for (final note in _repository.allInFull())
            (note: note, cited: _repository.cited(note.id)),
        ]);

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
  /// gives it a better title.
  Zettel? addFrom(Annotation mark, {String title = ''}) => _write(
    () => _repository.add(
      title: title.isEmpty ? _firstWords(mark.text ?? '') : title,
      source: Citation.of(annotationId: mark.id, bookId: mark.bookId),
      isAutoCreated: true,
    ),
  );

  /// The note that was made from [mark], where longer thoughts on it are. The
  /// oldest one, or null when there is none.
  String? notepadOf(Annotation mark) {
    for (final note in citing(mark.bookId)[mark.id] ?? const []) {
      if (byId(note.id)?.sources.first.annotationId == mark.id) return note.id;
    }
    return null;
  }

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

  void forgetDeleted() {
    if (_deleted == null) return;
    _deleted = null;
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
    _all = _byId = null;
    notifyListeners();
  }

  T? _write<T>(T? Function() write) {
    if (_isClosed) return null;
    T? result;
    try {
      result = write();
      _hasFailed = false;
      _deleted = null;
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
