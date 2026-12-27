import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Where the database and the app's own copies of the books live.
Future<Directory> libraryFolder() async {
  final localAppData = Platform.environment['LOCALAPPDATA'];
  // On Windows path_provider names the folder after the display name, which may
  // still change, and puts it in the profile that companies copy over the
  // network. The application ID is permanent.
  final folder = Platform.isWindows && localAppData != null
      ? p.join(localAppData, 'io.github.aelena.scholion')
      : (await getApplicationSupportDirectory()).path;
  return Directory(p.join(folder, 'library')).create(recursive: true);
}
