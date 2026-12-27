import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/library_database.dart';
import 'package:scholion/data/zettel_repository.dart';
import 'package:scholion/design/theme.dart';
import 'package:scholion/features/zettels/notes_controller.dart';
import 'package:scholion/ui/notes/notes_screen.dart';

import '../../graph_sample.dart';

/// The graph of ideas on the library of its approved screens.
class GraphRobot {
  GraphRobot(this.tester);

  final WidgetTester tester;
  late final LibraryDatabase database;
  late final ZettelRepository repository;
  late final NotesController notes;
  final opened = <(String, String)>[];

  Future<void> fill({bool isEmpty = false}) async {
    database = (await tester.runAsync(() => LibraryDatabase.open(null)))!;
    addTearDown(database.close);
    if (!isEmpty) fillGraph(database);
    repository = ZettelRepository(database);
    notes = NotesController(repository);
  }

  /// Shows the notes and presses `graph`.
  Future<void> show({
    Size size = const Size(1360, 900),
    Brightness brightness = Brightness.light,
    double pixelRatio = 1,
    double textScale = 1,
  }) async {
    tester.view
      ..devicePixelRatio = pixelRatio
      ..physicalSize = size * pixelRatio;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: appTheme(brightness),
        home: NotesScreen(
          notes: notes,
          onOpenPassage: (passage, noteId) async {
            opened.add((passage.annotationId, noteId));
            return true;
          },
          onOpenAddress: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await press('graph');
  }

  Future<void> press(String word, {bool last = false}) async {
    final found = find.text(word);
    await tester.tap(last ? found.last : found.first);
    await tester.pumpAndSettle();
  }
}
