import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/zettel_repository.dart';
import 'package:scholion/ui/graph/graph_items.dart';

import '../../large_graph.dart';

/// The size from docs/MILESTONES.md, Milestone 4b.
void main() {
  test('50 themes with 5,000 quotes open in time', () async {
    final database = await LibraryDatabase.open(null);
    addTearDown(database.close);
    fillLargeGraph(database);
    final notes = ZettelRepository(database);

    (int, int, int, int) open() {
      final watch = Stopwatch()..start();
      int lap() {
        final time = watch.elapsedMilliseconds;
        watch.reset();
        return time;
      }

      final graph = notes.ideas();
      final read = lap();
      final items = GraphItems(
        graph: graph,
        isPhone: false,
        textScaler: TextScaler.noScaling,
      );
      final drawing = items.draw(null);
      final all = lap();
      expect(graph.themes, hasLength(50));
      expect(graph.quoteCount, 5000);
      expect(drawing.spots.length, greaterThan(200));
      items.draw(graph.themes.first.id);
      final one = lap();
      notes.suggestFor(graph.themes.first.id);
      return (read, all, one, lap());
    }

    // The first one also warms up the compiler, which an app does not need.
    final first = open();
    final (read, all, one, suggest) = open();
    final report =
        'first $first, then read $read, all $all, one $one, '
        'suggest $suggest ms';
    printOnFailure(report);
    expect(read + all, lessThan(400), reason: report);
    expect(one + suggest, lessThan(200), reason: report);
  });
}
