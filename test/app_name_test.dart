import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholion/app_name.dart';

const _applicationId = 'io.github.aelena.scholion';

void main() {
  String read(String path) => File(path).readAsStringSync();

  test('every platform shows the same name as the app', () {
    expect(
      read('android/app/src/main/AndroidManifest.xml'),
      contains('android:label="$appName"'),
    );
    expect(
      read('ios/Runner/Info.plist'),
      matches(
        RegExp('<key>CFBundleDisplayName</key>\\s*<string>$appName</string>'),
      ),
    );
    expect(
      read('windows/runner/main.cpp'),
      contains('window.Create(L"$appName"'),
    );
    expect(
      read('windows/runner/Runner.rc'),
      contains('"ProductName", "$appName"'),
    );
  });

  test('the application ID is the one the owner chose', () {
    expect(
      read('android/app/build.gradle.kts'),
      contains('applicationId = "$_applicationId"'),
    );
    final ids = RegExp(r'PRODUCT_BUNDLE_IDENTIFIER = (\S+);')
        .allMatches(read('ios/Runner.xcodeproj/project.pbxproj'))
        .map((match) => match[1])
        .toSet();
    expect(ids, {_applicationId, '$_applicationId.RunnerTests'});
  });
}
