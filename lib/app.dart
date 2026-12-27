import 'package:material_ui/material_ui.dart';

import 'app_name.dart';
import 'design/theme.dart';
import 'features/library/sample_library.dart';
import 'ui/library/library_screen.dart';

class ScholionApp extends StatelessWidget {
  const ScholionApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: appName,
    debugShowCheckedModeBanner: false,
    theme: appTheme(Brightness.light),
    darkTheme: appTheme(Brightness.dark),
    // Milestone 1 replaces the sample with the user's own books.
    home: const LibraryScreen(
      books: sampleLibrary,
      syncStatus: sampleSyncStatus,
    ),
  );
}
