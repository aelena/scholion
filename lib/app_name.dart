/// The installed app's display name, kept in one place because it may change
/// before release.
///
/// Android, iOS and Windows each repeat it in their own project files, which
/// cannot read Dart. `test/app_name_test.dart` fails if any of them differs.
const appName = 'Scholion Reader';

/// The heading on the library screen, which the owner keeps shorter.
const libraryHeading = 'Scholion';
