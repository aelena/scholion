import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scholion/design/theme.dart';
import 'package:scholion/features/library/book.dart';
import 'package:scholion/features/library/sample_library.dart';
import 'package:scholion/ui/library/library_screen.dart';

const desktop = Size(1360, 900);
const tablet = Size(820, 1180);
const phone = Size(390, 844);

const onWindows = TargetPlatformVariant({TargetPlatform.windows});
const onAndroid = TargetPlatformVariant({TargetPlatform.android});

/// Shows the library in a window of [size] logical pixels.
Future<void> showLibrary(
  WidgetTester tester, {
  required Size size,
  Brightness brightness = Brightness.light,
  double textScale = 1,
  double pixelRatio = 1,
  List<Book> books = sampleLibrary,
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
      home: LibraryScreen(books: books, syncStatus: sampleSyncStatus),
    ),
  );
  await tester.pumpAndSettle();
}
