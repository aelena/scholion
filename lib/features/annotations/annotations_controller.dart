import 'package:flutter/foundation.dart';

import '../../data/annotation.dart';
import '../../data/annotation_repository.dart';
import '../../data/ink.dart';
import '../../data/zettel.dart';
import '../../data/zettel_repository.dart';

/// One step that can be undone: each annotation as it was and as it became.
class _Step {
  _Step(this.changes, {this.notedId});

  final List<({Annotation? before, Annotation? after})> changes;

  /// The annotation whose note is still being written, if that is what it is.
  String? notedId;

  /// What the step took out of linked notes, and those deleted along with it.
  List<RemovedCitation> cited = const [];
  List<Zettel> notes = const [];
}

/// The annotations of one open book, and undo for everything done to them.
class AnnotationsController extends ChangeNotifier {
  AnnotationsController(this._repository, this.bookId, {this.onCited}) {
    for (final annotation in _repository.ofBook(bookId)) {
      _byId[annotation.id] = annotation;
    }
    _sort();
  }

  final AnnotationRepository _repository;
  final String bookId;

  /// Called when a change here also changed the notes that cite something.
  final VoidCallback? onCited;

  final _byId = <String, Annotation>{};
  List<Annotation> _all = const [];
  final _done = <_Step>[];
  final _undone = <_Step>[];
  bool _hasFailed = false;
  bool _isClosed = false;

  static const _maxSteps = 200;

  /// In the order of the book. A new list whenever anything changed.
  List<Annotation> get all => _all;
  Annotation? byId(String? id) => _byId[id];

  /// The last change could not be written, such as on a full disk.
  bool get hasFailed => _hasFailed;

  /// The colour used last, for highlighting by keyboard.
  HighlightColor get lastColor => _lastColor;
  HighlightColor _lastColor = HighlightColor.ochre;

  /// Marks [passages] as one step. Empty when it could not be written.
  List<Annotation> highlight(List<Passage> passages, HighlightColor color) {
    final now = DateTime.now();
    final added = [
      for (final passage in passages)
        Annotation.highlight(
          bookId: bookId,
          passage: passage,
          color: color,
          now: now,
        ),
    ];
    _lastColor = color;
    return _do(_Step([for (final it in added) (before: null, after: it)]))
        ? added
        : const [];
  }

  void setColor(String id, HighlightColor color) {
    final before = _byId[id];
    if (before == null) return;
    _lastColor = color;
    if (before.colorName == color.name) return;
    _do(_Step([(before: before, after: before.withColor(color))]));
  }

  /// Keeps [note]. While the user goes on writing, call it as often as needed:
  /// until [endNote] all of it counts as one step. False if it is not kept.
  bool setNote(String id, String note) {
    final before = _byId[id];
    if (before == null) return false;
    final after = before.withNote(note);
    if (after.note == before.note) return true;
    final last = _done.lastOrNull;
    if (last?.notedId == id) {
      if (_write([(before: before, after: after)]) == null) return false;
      last!.changes[0] = (before: last.changes[0].before, after: after);
      notifyListeners();
      return true;
    }
    return _do(_Step([(before: before, after: after)], notedId: id));
  }

  /// The strokes written last, which the next one may join.
  ({String id, int pageIndex, List<InkStroke> strokes, Duration end})? _writing;

  /// The pause that ends one piece of ink, from docs/SPEC.md, 3.3.
  static const _inkPause = Duration(seconds: 2);

  /// Every stroke writes the whole piece again, so a piece must stay small
  /// however fast somebody writes.
  static const _maxPoints = 4000;

  /// Keeps one stroke at once, so that a crash loses at most the next one.
  /// [start] and [end] are on the clock of the pointer events.
  bool addStroke(
    int pageIndex,
    InkStroke stroke, {
    required Duration start,
    required Duration end,
  }) {
    final last = _writing;
    final before = _byId[last?.id];
    final canJoin =
        last != null &&
        before != null &&
        last.pageIndex == pageIndex &&
        start - last.end < _inkPause &&
        // Nothing was undone or erased since.
        identical(_done.lastOrNull?.changes.first.after, before) &&
        last.strokes.fold(0, (sum, it) => sum + it.points.length) < _maxPoints;
    final strokes = [if (canJoin) ...last.strokes, stroke];
    final after = canJoin
        ? before.withStrokes(pageIndex, strokes)
        : Annotation.ink(
            bookId: bookId,
            pageIndex: pageIndex,
            strokes: strokes,
            now: DateTime.now(),
          );
    if (!_do(_Step([(before: canJoin ? before : null, after: after)]))) {
      return false;
    }
    _writing = (id: after.id, pageIndex: pageIndex, strokes: strokes, end: end);
    return true;
  }

  /// Leaves only [strokes] of a piece of ink, or nothing of it.
  bool keepStrokes(String id, List<InkStroke> strokes) {
    final before = _byId[id];
    final pageIndex = before?.pdfAnchor?.pageIndex;
    if (before == null || pageIndex == null) return false;
    if (strokes.isEmpty) return delete(id);
    return _do(
      _Step([(before: before, after: before.withStrokes(pageIndex, strokes))]),
    );
  }

  /// Gives a piece of ink another colour.
  void setInkColor(String id, PenColor color) {
    final strokes = switch (_byId[id]?.ink) {
      final ink? => decodeInk(ink),
      null => null,
    };
    if (strokes == null) return;
    if (strokes.every((stroke) => stroke.color == color.name)) return;
    keepStrokes(id, [for (final stroke in strokes) stroke.withColor(color)]);
  }

  void endNote() => _done.lastOrNull?.notedId = null;

  bool delete(String id) {
    final before = _byId[id];
    return before != null && _do(_Step([(before: before, after: null)]));
  }

  bool get canUndo => _done.isNotEmpty;
  bool get canRedo => _undone.isNotEmpty;

  /// Takes the last step back. Returns what it touched, to show it.
  List<Annotation> undo() => _move(_done, _undone, isUndo: true);

  /// Does again what was undone last.
  List<Annotation> redo() => _move(_undone, _done, isUndo: false);

  List<Annotation> _move(
    List<_Step> from,
    List<_Step> to, {
    required bool isUndo,
  }) {
    endNote();
    if (from.isEmpty) return const [];
    final changes = [
      for (final (:before, :after) in from.last.changes)
        isUndo
            ? (before: after, after: before)
            : (before: before, after: after),
    ];
    final step = from.last;
    final cited = isUndo
        ? _write(changes, cited: step.cited, notes: step.notes)
        : _write(changes);
    if (cited == null) return const [];
    // Notes that went with a highlight are deleted by hand again, if at all.
    step
      ..cited = cited
      ..notes = const [];
    to.add(from.removeLast());
    notifyListeners();
    return [for (final (:before, :after) in changes) (after ?? before)!];
  }

  bool _do(_Step step) {
    if (step.changes.isEmpty) return false;
    endNote();
    final cited = _write(step.changes);
    if (cited == null) return false;
    step.cited = cited;
    _done.add(step);
    if (_done.length > _maxSteps) _done.removeAt(0);
    _undone.clear();
    notifyListeners();
    return true;
  }

  /// The notes that lost a citation in the last deletion.
  Set<String> get lastUncited => {
    for (final removed in _done.lastOrNull?.cited ?? const <RemovedCitation>[])
      removed.zettelId,
  };

  /// Makes undoing the last deletion also bring back [notes].
  void addToLastStep(Iterable<Zettel> notes) =>
      _done.lastOrNull?.notes = [..._done.last.notes, ...notes];

  /// Written before it is shown, so that the page never shows what is not kept.
  /// Null when that failed, or else what notes no longer cite.
  List<RemovedCitation>? _write(
    List<({Annotation? before, Annotation? after})> changes, {
    List<RemovedCitation> cited = const [],
    List<Zettel> notes = const [],
  }) {
    if (_isClosed) return null;
    final List<RemovedCitation> removed;
    try {
      removed = _repository.apply(
        cited: cited,
        notes: notes,
        saved: [for (final change in changes) ?change.after],
        deleted: [
          for (final (:before, :after) in changes)
            if (after == null) before!,
        ],
      );
    } on Exception {
      _hasFailed = true;
      notifyListeners();
      return null;
    }
    _hasFailed = false;
    for (final (:before, :after) in changes) {
      if (after == null) {
        _byId.remove(before!.id);
      } else {
        _byId[after.id] = after;
      }
    }
    _sort();
    if (removed.isNotEmpty || cited.isNotEmpty || notes.isNotEmpty) {
      onCited?.call();
    }
    return removed;
  }

  /// By page, then by place in the text, which suits columns. Ink has no place
  /// in the text and follows by height. What has no page comes last, but is
  /// never left out.
  void _sort() {
    (int, int, double) place(Annotation it) => switch (it.anchor) {
      // Those of an e-book are compared by their CFI below.
      EpubAnchor() => (0, 0, 0),
      null => (1 << 40, 0, 0),
      PdfAnchor(:final pageIndex, :final charStart?) => (
        pageIndex,
        0,
        charStart.toDouble(),
      ),
      PdfAnchor(:final pageIndex, :final rects) => (
        pageIndex,
        1,
        rects.firstOrNull?.top ?? 0,
      ),
    };
    final placed = [for (final it in _byId.values) (place(it), it)]
      ..sort((a, b) {
        for (final order in [
          a.$1.$1.compareTo(b.$1.$1),
          a.$1.$2.compareTo(b.$1.$2),
          a.$1.$3.compareTo(b.$1.$3),
        ]) {
          if (order != 0) return order;
        }
        if ((a.$2.anchor, b.$2.anchor) case (
          EpubAnchor(cfi: final first),
          EpubAnchor(cfi: final second),
        )) {
          final order = EpubAnchor.compare(first, second);
          if (order != 0) return order;
        }
        return a.$2.id.compareTo(b.$2.id);
      });
    _all = List.unmodifiable([for (final (_, it) in placed) it]);
  }

  /// Nothing can be written from now on, because the library is closing.
  void close() => _isClosed = true;
}
