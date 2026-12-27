import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/idea_graph.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/zettel.dart';
import 'package:scholion/data/zettel_repository.dart';
import 'package:scholion/features/zettels/notes_controller.dart';

import '../graph_sample.dart';

void main() {
  late LibraryDatabase database;
  late ZettelRepository notes;
  late NotesController controller;

  setUp(() async {
    database = await LibraryDatabase.open(null);
    fillGraph(database);
    notes = ZettelRepository(database);
    controller = NotesController(notes);
    database.db.execute('DELETE FROM sync_outbox');
  });
  tearDown(() => database.close());

  List<String> names(Iterable<GraphNote> all) => [
    for (final note in all) note.title,
  ];
  int waiting() => database.db.select('SELECT * FROM sync_outbox').length;

  test('themes gather quotes, and a shared quote joins them', () {
    final graph = notes.ideas();
    expect(names(graph.themes), [
      'attention',
      'dark psychology',
      'habit',
      'manifesting',
    ]);
    expect(names(graph.others), [
      'Attention is a choice',
      'Saying it until it is so',
    ]);
    expect((graph.quoteCount, graph.bookCount), (19, 9));
    expect(names(graph.themesOf(quoteId(6))), [
      'dark psychology',
      'manifesting',
    ]);
    expect(names(graph.notesOf(quoteId(6))), ['Saying it until it is so']);
    final theme = graph.note(manifesting)!;
    expect(
      [for (final it in graph.sharing(theme)) (it.theme.title, it.count)],
      [('attention', 1), ('dark psychology', 1), ('habit', 1)],
    );
    // Those that lead elsewhere come first.
    expect(graph.bestQuotes(theme).take(3), [
      quoteId(6),
      quoteId(16),
      quoteId(17),
    ]);
    expect(graph.link(choice, habit)!.relation, LinkRelation.contradicts);
    expect(graph.link(habit, choice), isNull);
  });

  test('a note that touches no theme stays out', () {
    notes.add(title: 'Groceries');
    expect(names(notes.ideas().others), isNot(contains('Groceries')));
  });

  test('the word theme makes one, however it is written', () {
    notes.edit(choice, tags: ['mind', ' Theme']);
    expect(names(notes.ideas().themes), contains('Attention is a choice'));
  });

  test('a link to a note that is gone is left out', () {
    notes.delete(habit);
    final graph = notes.ideas();
    expect(graph.linksFrom(darkPsychology), isEmpty);
    expect(graph.themesOf(quoteId(18)), isEmpty);
  });

  test('a quote is taken out of a theme and put back', () {
    controller.uncite(manifesting, quoteId(6));
    expect(names(notes.ideas().themesOf(quoteId(6))), ['dark psychology']);
    expect(waiting(), 1);
    controller.undoRemoval();
    expect(notes.ideas().themesOf(quoteId(6)), hasLength(2));
    expect(controller.removed, isNull);
  });

  test('a link needs no mention in the text', () {
    controller.link(habit, attention, LinkRelation.supports);
    expect(notes.linkingTo(attention).map((it) => it.id), contains(habit));
    // Writing on does not take it away.
    notes.edit(habit, body: 'Whatever is repeated settles in.');
    expect(notes.linkedFrom(habit).single.relation, LinkRelation.supports);
    controller.link(habit, attention, LinkRelation.extending);
    expect(notes.linkedFrom(habit).single.relation, LinkRelation.extending);
    controller.link(habit, habit, LinkRelation.related);
    expect(notes.linkedFrom(habit), hasLength(1));
  });

  test('removing a link leaves its words in the text', () {
    notes.edit(choice, body: 'Not a [[$manifesting|manifesting|wish]].');
    expect(notes.linkedFrom(choice), hasLength(3));
    controller.unlink(choice, manifesting);
    expect(notes.byId(choice)!.body, 'Not a wish.');
    expect(notes.linkedFrom(choice), hasLength(2));
    controller.undoRemoval();
    expect(notes.byId(choice)!.body, contains('[[$manifesting|'));
    expect(notes.linkedFrom(choice), hasLength(3));
  });

  test('suggests a quote that shares an uncommon word', () {
    final found = notes.suggestFor(manifesting);
    final clean = found.firstWhere(
      (it) => it.passage.annotationId == quoteId(18),
    );
    expect(clean.words, contains('thoughts'));
    final has = notes.byId(manifesting)!.sources.map((it) => it.annotationId);
    for (final it in found) {
      expect(has, isNot(contains(it.passage.annotationId)));
    }

    controller.dismiss(quoteId(18), themeId: manifesting);
    expect(
      notes.suggestFor(manifesting).map((it) => it.passage.annotationId),
      isNot(contains(quoteId(18))),
    );
    // It stays on this device.
    expect(waiting(), 0);
  });

  test('a library that has pen ink already gets the new table', () async {
    final folder = Directory.systemTemp.createTempSync('scholion');
    addTearDown(() => folder.deleteSync(recursive: true));
    final path = '${folder.path}/library.db';
    final old = await LibraryDatabase.open(path);
    old.db
      ..execute('DROP TABLE dismissed_suggestions')
      ..userVersion = 3;
    old.close();
    final now = await LibraryDatabase.open(path);
    expect(now.db.select('SELECT * FROM dismissed_suggestions'), isEmpty);
    now.close();
  });

  test('a new theme from a quote stays when the quote goes', () {
    final quote = notes.ideas().passage(quoteId(1))!;
    final theme = controller.addFromPassage(
      quote,
      title: 'matter',
      isTheme: true,
    )!;
    expect(names(notes.ideas().themesOf(quoteId(1))), [
      'manifesting',
      'matter',
    ]);
    notes.uncite(theme.id, quoteId(1));
    expect(notes.isLeftOver(theme.id), isFalse);
  });
}
