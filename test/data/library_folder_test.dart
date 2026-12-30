import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:scholion/data/library_folder.dart';

void main() {
  late Directory folder;
  late String localAppData, profile, hidden, visible;
  setUp(() {
    folder = Directory.systemTemp.createTempSync('scholion');
    profile = folder.path;
    localAppData = p.join(profile, 'AppData', 'Local');
    hidden = p.join(localAppData, 'io.github.aelena.scholion');
    visible = p.join(profile, 'Scholion');
  });
  tearDown(() => folder.deleteSync(recursive: true));

  void makeLibrary(String place) =>
      File(p.join(place, 'library', 'library.db')).createSync(recursive: true);

  String find({required bool isStoreApp}) => windowsFolder(
    localAppData: localAppData,
    profile: profile,
    isStoreApp: isStoreApp,
  );

  test('a new library of the Store app stays when the app is removed', () {
    expect(find(isStoreApp: true), visible);
    expect(find(isStoreApp: false), hidden);
  });

  test('the Store app and the download find each other\'s library', () {
    makeLibrary(hidden);
    expect(find(isStoreApp: true), hidden);
    expect(find(isStoreApp: false), hidden);
    Directory(hidden).deleteSync(recursive: true);
    makeLibrary(visible);
    expect(find(isStoreApp: true), visible);
    expect(find(isStoreApp: false), visible);
  });

  test('a library started later by an older download hides nothing', () {
    makeLibrary(visible);
    makeLibrary(hidden);
    expect(find(isStoreApp: true), visible);
    expect(find(isStoreApp: false), visible);
  });

  test('another folder called Scholion is not taken for a library', () {
    Directory(visible).createSync();
    expect(find(isStoreApp: false), hidden);
  });
}
