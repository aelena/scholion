import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/data/idea_graph.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/zettel.dart';
import 'package:scholion/data/zettel_repository.dart';
import 'package:scholion/features/graph/graph_drawing.dart';
import 'package:scholion/features/graph/graph_layout.dart';

import '../../graph_sample.dart';

const _spacing = GraphSpacing(
  cell: Size(480, 370),
  ring: 78,
  focusRing: Size(320, 215),
  reach: 150,
  gap: 12,
  lineGap: 10,
  margin: 24,
  aspect: 1.25,
  showsWords: true,
);

GraphLayout _layout(IdeaGraph graph) => GraphLayout(
  graph: graph,
  spacing: _spacing,
  measure: (mark, id) => switch (mark) {
    GraphMark.dot => const Size.square(8),
    GraphMark.joint || GraphMark.circle => const Size.square(12),
    GraphMark.theme || GraphMark.center => const Size(180, 44),
    _ => const Size(172, 90),
  },
  measureWord: (_) => const Size(70, 22),
);

Map<String, Rect> _places(GraphDrawing drawing) => {
  for (final spot in drawing.spots) spot.id: spot.rect,
};

void _expectNoOverlap(GraphDrawing drawing) {
  final spots = drawing.spots;
  for (final (i, a) in spots.indexed) {
    for (final b in spots.skip(i + 1)) {
      expect(a.rect.overlaps(b.rect), isFalse, reason: '${a.id} on ${b.id}');
    }
    expect((Offset.zero & drawing.size).contains(a.rect.topLeft), isTrue);
    expect((Offset.zero & drawing.size).contains(a.rect.bottomRight), isTrue);
  }
}

void main() {
  late LibraryDatabase database;
  late ZettelRepository notes;

  setUp(() async {
    database = await LibraryDatabase.open(null);
    fillGraph(database);
    notes = ZettelRepository(database);
  });
  tearDown(() => database.close());

  test('is the same after the edges are made again', () {
    final before = _layout(notes.ideas());
    final all = _places(before.all());
    final one = _places(before.one(manifesting, suggested: quoteId(18)));
    notes.rebuildEdges();
    final after = _layout(notes.ideas());
    expect(_places(after.all()), all);
    expect(_places(after.one(manifesting, suggested: quoteId(18))), one);
    expect(all, hasLength(4 + 19 + 2));
  });

  test('nothing stands on something else', () {
    final graph = notes.ideas();
    _expectNoOverlap(_layout(graph).all());
    for (final theme in graph.themes) {
      _expectNoOverlap(_layout(graph).one(theme.id));
    }
  });

  test('a quote in two themes is joined with both', () {
    final drawing = _layout(notes.ideas()).all();
    final ends = [
      for (final line in drawing.lines)
        if (line.stroke == GraphStroke.gathers && line.to == quoteId(6))
          line.from,
    ];
    expect(ends, unorderedEquals([manifesting, darkPsychology]));
    // And leads from one to the other.
    final one = _layout(notes.ideas()).one(manifesting);
    expect(
      one.spots.where((it) => it.id == darkPsychology).single.mark,
      GraphMark.theme,
    );
    expect(
      one.lines.where((it) => it.to == quoteId(6)).map((it) => it.from),
      containsAll([manifesting, darkPsychology]),
    );
  });

  test('links have their word and direction', () {
    final drawing = _layout(notes.ideas()).all();
    final line = drawing.link(choice, habit)!;
    expect(line.relation, LinkRelation.contradicts);
    expect(line.word, isNotNull);
    final to = _places(drawing)[habit]!.center;
    expect((line.end - to).distance, lessThan((line.start - to).distance));
    expect(drawing.link(habit, choice), isNull);
  });

  test('two that link to each other have two words', () {
    notes.link(habit, darkPsychology, LinkRelation.supports);
    final drawing = _layout(notes.ideas()).all();
    final one = drawing.link(habit, darkPsychology)!.word!;
    final other = drawing.link(darkPsychology, habit)!.word!;
    expect(one.overlaps(other), isFalse);
  });

  test('a theme draws its twelve best connected quotes', () {
    for (var i = 1; i <= 19; i++) {
      notes.cite(
        habit,
        Citation.of(annotationId: quoteId(i), bookId: 'bk_wattles'),
      );
    }
    final drawing = _layout(notes.ideas()).one(habit);
    expect(
      drawing.spots.where((it) => it.mark == GraphMark.quote),
      hasLength(GraphLayout.mostQuotes),
    );
    _expectNoOverlap(drawing);
  });

  test('a theme without quotes is drawn, and no themes are nothing', () {
    for (final id in [manifesting, darkPsychology, attention, habit]) {
      notes.delete(id);
    }
    expect(_layout(notes.ideas()).all().spots, isEmpty);
    final alone = notes.add(title: 'silence', tags: const [themeTag]).id;
    expect(_layout(notes.ideas()).all().spots.single.id, alone);
    expect(_layout(notes.ideas()).one(alone).spots.single.id, alone);
  });
}
