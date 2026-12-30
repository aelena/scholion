# M5: reading EPUB, MOBI and AZW3

Builds on [m0-epub.md](m0-epub.md). What the spec leaves open, decided the simplest way that can be changed later. **The synced format is unchanged**: highlights use the `epub` anchor of docs/SPEC.md, 3.3.

## How a book is shown
- `BookServer` hands the book, the page and the fonts to the web view from `127.0.0.1`, on a random port, under a random path and only under that host name. Every answer carries the Content Security Policy.
- foliate-js is the author's own, unmodified. The app's part is `assets/reader/reader.js`, `clean.js` and `words.js`.
- **Chapters are cleaned before they are shown**, in all three formats. What is removed from the text leaves an empty hidden element, because the address of a highlight counts elements. Without that, the same highlight would have another address in another app.
- Font sizes in pixels and points become relative ones, or many books would ignore the text size.
- `construct-style-sheets-polyfill`, which m0-epub.md expected to need, is not used by this version of foliate-js.

## Choices
| Question | Choice |
|---|---|
| What is a page? | 1,500 bytes of the chapter's text. A page number so means the same place at every text size and on every device. For books with fixed pages it is the page |
| Turning or scrolling? | Turning, one column. `text` > `moving` changes it |
| Where are the text settings kept? | One set for all e-books, on this device only, because a phone and a desktop need different ones |
| `smaller` and `larger`? | They change the text, since an e-book's page has no other size. `whole page` and `full width` are gone |
| Highlight not found? | Its address is tried, then its words with those around them, then it is listed as `unplaced`. What is stored is never rewritten |
| Books with fixed pages? | They can be read and searched, and words copied. Highlighting them can come later |
| Pen? | Only in PDFs, as before: an e-book has no page that keeps its shape |
| Links in a book? | Inside the book they lead there, with a way back. `http`, `https` and `mailto` open in the system's browser, and nothing else opens |

## Platform settings
- **Windows**: the web view does not give the keyboard back, so the app asks for it through a small channel in `flutter_window.cpp`. Its files are kept in the app's own folder. One compiler switch in `windows/CMakeLists.txt` keeps the plugin building. SmartScreen and WebView2's crash reports are off, because they send Microsoft information about what is open. SmartScreen protects nothing here: no web page can open inside the app, which a test checks.
- **Android**: the app now has the `INTERNET` permission, which Android demands even for the device's own address. Unencrypted traffic is allowed to `127.0.0.1` only.
- **iPad**: `NSAllowsLocalNetworking`.

## Tests
`integration_test/ebook_test.dart` runs the real web view on Windows, an Android emulator and an iPad simulator, for each format: a highlight stays on its words after the text grows, after another font and scrolling, and after the book is reopened; a wrong address falls back to the words, and missing words to `unplaced`; a hostile book runs nothing and reaches nothing, while the same book without the protection does both.

## Known limits
- WebView2 is part of Windows 11 and of updated Windows 10. Where it is missing, the book says that it could not be opened.
- `flutter_inappwebview` is a beta, and Microsoft plans to remove headers its Windows part uses. `BookPage` is the only class that knows it.
- Books with copy protection cannot be opened.
