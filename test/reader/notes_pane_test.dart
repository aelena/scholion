import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/data/annotation.dart';
import 'package:scholion/design/theme.dart';
import 'package:scholion/ui/reader/notes_pane.dart';
import 'package:scholion/ui/widgets/line_field.dart';

void main() {
  Annotation mark(int number, {String? note}) {
    final mark = Annotation.highlight(
      bookId: 'bk_1',
      passage: (
        text: 'Words number $number',
        anchor: PdfAnchor(pageIndex: number - 1, rects: const []),
      ),
      color: HighlightColor.ochre,
      now: DateTime.now(),
    );
    return mark.withNote(note);
  }

  Future<void> show(
    WidgetTester tester,
    List<Annotation> marks, {
    String? current,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(300, 700);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: appTheme(Brightness.light),
        home: Scaffold(
          body: NotesPane(
            marks: marks,
            current: current,
            editing: null,
            onChosen: (_) {},
            onEdit: (_) {},
            onChanged: (_, _) => true,
            onDone: () {},
            onDelete: (_) {},
            onDeleteNote: (_) {},
            onOpenAddress: (_) {},
            citing: {
              marks.last.id: [(id: 'z_1', title: 'On judgment')],
            },
            onNotepad: (_) {},
            inkPageAt: (_) => null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final marks = [
    for (var i = 1; i <= 120; i++) mark(i, note: i == 70 ? 'Una época' : null),
  ];

  testWidgets('a long list has pages', (tester) async {
    await show(tester, marks);
    expect(find.text('120 highlights, one note'), findsOneWidget);
    expect(find.text('1 to 50 of 120'), findsOneWidget);
    expect(find.text('previous'), findsNothing);
    await tester.tap(find.text('next'));
    await tester.pumpAndSettle();
    expect(find.text('“Words number 51”'), findsOneWidget);

    // Pressing a highlight in the book leads to its page of the list.
    await show(tester, marks, current: marks[109].id);
    expect(find.text('101 to 120 of 120'), findsOneWidget);
    expect(find.text('“Words number 110”'), findsOneWidget);
    expect(find.text('next'), findsNothing);
  });

  testWidgets('a long list can be searched', (tester) async {
    await show(tester, marks);
    Future<void> search(String words) async {
      await tester.enterText(find.byType(TextField), words);
      await tester.pumpAndSettle();
    }

    await search('EPOCA');
    expect(find.text('“Words number 70”'), findsOneWidget);
    expect(find.text('one highlight, one note'), findsOneWidget);
    // By the name of a linked note on it.
    await search('judgment');
    expect(find.text('“Words number 120”'), findsOneWidget);
    await search('nowhere');
    expect(find.text('Nothing matches.'), findsOneWidget);
    // What is pressed in the book is shown all the same.
    await show(tester, marks, current: marks[4].id);
    expect(find.text('“Words number 5”'), findsOneWidget);
  });

  testWidgets('a short list has neither', (tester) async {
    await show(tester, marks.take(3).toList());
    expect(find.byType(LineField), findsNothing);
    expect(find.text('three highlights'), findsOneWidget);
    expect(find.text('next'), findsNothing);
  });
}
