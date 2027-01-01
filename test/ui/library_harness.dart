import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/design/theme.dart';
import 'package:scholion/data/book.dart';
import 'package:scholion/data/deep_link.dart';
import 'package:scholion/data/formats/book_inspection.dart';
import 'package:scholion/features/library/library_controller.dart';
import 'package:scholion/ui/library/import_notice.dart';
import 'package:scholion/ui/library/library_screen.dart';

import 'sample_library.dart';

const desktop = Size(1360, 900);
const tablet = Size(820, 1180);
const phone = Size(390, 844);

const onWindows = TargetPlatformVariant({TargetPlatform.windows});
const onAndroid = TargetPlatformVariant({TargetPlatform.android});

/// The line after an import in which one file failed.
final sampleNotice = ImportNotice(
  report: const ImportReport(
    total: 14,
    added: 12,
    alreadyHere: 1,
    failures: [(name: 'broken.pdf', problem: BookProblem.damaged)],
    isRunning: false,
  ),
  onStop: () {},
  onDismiss: () {},
);

/// A link to a book that is on the computer and not in the library.
final sampleOffer = LostNotice(
  lost: const LostLink(
    DeepLink(bookId: 'bk_1'),
    file: '/books/On the Shortness of Life.epub',
  ),
  onAdd: () {},
  onClose: () {},
);

/// Shows the library in a window of [size] logical pixels.
Future<void> showLibrary(
  WidgetTester tester, {
  required Size size,
  Brightness brightness = Brightness.light,
  double textScale = 1,
  double pixelRatio = 1,
  List<Book> books = sampleLibrary,
  Widget? notice,
  ValueChanged<Book>? onSave,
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
      home: LibraryScreen(
        books: books,
        search: (query) => query.isEmpty
            ? null
            : {
                for (final book in books)
                  if ('${book.title} ${book.authorLine}'.toLowerCase().contains(
                    query,
                  ))
                    book.id,
              },
        onImport: () {},
        onSave: onSave ?? (_) {},
        onRead: (book) async => book,
        countNotes: (_) => 0,
        onNotes: (_) {},
        onMore: (book) async => book,
        onNewProject: () async => null,
        notice: notice,
        syncStatus: sampleSyncStatus,
      ),
    ),
  );
  await tester.pumpAndSettle();
}
