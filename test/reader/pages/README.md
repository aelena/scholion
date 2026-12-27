# Pictures of the real e-book page

A widget test has no web view. `ebook_golden_test.dart` puts these pictures in its place, so that its images show the whole screen.

They were taken in Chromium with `assets/reader/`, the book of `sample_epub.dart` and the look that the app sends to the page (`EBOOK_LOOKS=<folder> flutter test test/reader/ebook_golden_test.dart` writes it down). `boxes.json` says where the highlight is in each. They do not have to be redone when the page changes: what the page does is tested in `integration_test/ebook_test.dart`.
