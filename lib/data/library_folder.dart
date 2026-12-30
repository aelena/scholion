import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Where the database and the app's own copies of the books live.
Future<Directory> libraryFolder() async {
  final localAppData = Platform.environment['LOCALAPPDATA'];
  final profile = Platform.environment['USERPROFILE'];
  final folder = Platform.isWindows && localAppData != null && profile != null
      ? windowsFolder(
          localAppData: localAppData,
          profile: profile,
          isStoreApp: _isStoreApp(),
        )
      : (await getApplicationSupportDirectory()).path;
  return Directory(p.join(folder, 'library')).create(recursive: true);
}

/// The folder that holds the library on Windows. The download and the app from
/// the Microsoft Store find each other's library.
///
/// Windows hides what a Store app creates in [localAppData], and deletes it
/// with the app, so there a new library goes into [profile]. See
/// docs/decisions/microsoft-store.md.
String windowsFolder({
  required String localAppData,
  required String profile,
  required bool isStoreApp,
}) {
  final visible = p.join(profile, 'Scholion');
  // path_provider would name the folder after the display name, which may still
  // change, and put it in the profile that companies copy over the network. The
  // application ID is permanent.
  final hidden = p.join(localAppData, 'io.github.aelena.scholion');
  // This one first: it is only ever made when there is no other, and an older
  // download may have started an empty one since.
  for (final folder in [visible, hidden]) {
    if (File(p.join(folder, 'library', 'library.db')).existsSync()) {
      return folder;
    }
  }
  return isStoreApp ? visible : hidden;
}

/// Whether Windows runs this program from an installed package.
bool _isStoreApp() => using((arena) {
  final length = arena<Uint32>()..value = 0;
  final answer = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<
        Int32 Function(Pointer<Uint32>, Pointer<Utf16>),
        int Function(Pointer<Uint32>, Pointer<Utf16>)
      >('GetCurrentPackageFullName')(length, nullptr);
  const notInstalled = 15700; // APPMODEL_ERROR_NO_PACKAGE
  return answer != notInstalled;
});
