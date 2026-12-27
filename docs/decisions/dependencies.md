# Dependencies

Every dependency supports Windows, Android and iOS and is compatible with GPL-3.0-or-later.

| Dependency | Licence | Why |
|---|---|---|
| Flutter 3.50.4 | BSD-3-Clause | The framework. Pinned in `.github/workflows/ci.yml` and `scripts/cloud-setup.sh` |
| `material_ui` | BSD-3-Clause | Text field, text selection and app shell. By the Flutter team; replaces the deprecated `package:flutter/material.dart`. Its own look is switched off in `lib/design/theme.dart` |
| `sqlite3` 3.9 | MIT; SQLite itself is public domain | The database. Brings its own SQLite with FTS5, so search behaves the same everywhere. The build downloads it from the package's GitHub releases |
| `file_picker` 13.6 | MIT | Choosing files and folders. The Flutter team's `file_selector` 1.1 was the first choice, but on Android it reads every chosen file into memory, which 200 books would exhaust |
| `path_provider`, `path`, `crypto` | BSD-3-Clause | Where the app may keep files, joining paths, and SHA-256. By the Flutter and Dart teams |
| `xml` | MIT | Reading EPUB and XMP metadata |
| `pdfrx` 3.9 | MIT; PDFium itself is BSD-3-Clause and Apache-2.0 | Showing PDFs, their links and outline, and finding words in them. Tested in Milestone 0. The build downloads PDFium from the package's GitHub releases |
| `app_links` 7.2 | Apache-2.0, which GPL-3.0 allows | Receiving `scholion://` links on Windows, Android and iOS. The app itself registers them on Windows, in `windows/runner/main.cpp` |
| `markdown` 7.4 | BSD-3-Clause | Reading the Markdown of notes. Pure Dart, so it runs everywhere; the app draws the result itself. By the Dart team |
| `pdfium_dart` 0.4, `ffi` | MIT; BSD-3-Clause | Writing highlights and ink into a copy of a PDF, which `pdfrx` cannot do. Both were already in the app as parts of `pdfrx`, so nothing is added to it |
| `url_launcher` 6.3 | BSD-3-Clause | Opening a web address from a book in the system browser. By the Flutter team |
| `flutter_inappwebview` 6.2.0-beta.3 | Apache-2.0, which GPL-3.0 allows | The web view that shows e-books: WebView2, Android WebView and WKWebView. The beta that was tested in Milestone 0 |
| `integration_test` (development only) | BSD-3-Clause | Driving the running app in CI. Part of Flutter |
| `flutter_lints` (development only) | BSD-3-Clause | Analyzer rules |

## Bundled JavaScript
Shows EPUB, MOBI and AZW3 books inside the web view. In `assets/reader/foliate-js/`, unmodified, with the licences beside it and in the app's licence list.

| Part | Licence | Taken from |
|---|---|---|
| foliate-js | MIT | `johnfactotum/foliate-js`, commit `78914aef4466eb960965702401634c2cb348e9b1` of 2026-05-01. Only the files the app uses |
| zip.js and fflate | BSD-3-Clause and MIT | `vendor/` of the same commit |

To update: copy the same files from a newer commit, change the commit here, and see that `integration_test/ebook_test.dart` passes on Windows, Android and iPad.

## Bundled fonts
SIL Open Font License 1.1, with the licence text beside each font and in the app's licence list. Taken unmodified from the `@expo-google-fonts` packages on npm, which repackage Google Fonts.

| Font | Package version |
|---|---|
| Cormorant Garamond 400, 500 | 0.4.1 |
| EB Garamond 400, 400 italic, 500 | 0.4.3 |
| IBM Plex Mono 400 | 0.4.2 |
