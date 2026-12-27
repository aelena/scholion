import 'package:material_ui/material_ui.dart';

import 'app_name.dart';
import 'design/theme.dart';
import 'ui/library/library_home.dart';

class ScholionApp extends StatelessWidget {
  const ScholionApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: appName,
    debugShowCheckedModeBanner: false,
    theme: appTheme(Brightness.light),
    darkTheme: appTheme(Brightness.dark),
    home: const LibraryHome(),
  );
}
