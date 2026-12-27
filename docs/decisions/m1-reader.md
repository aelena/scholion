# Milestone 1: the PDF reader

Points the spec and the design leave open. Each is easy to reverse. The synced file format is unchanged.

**Engine**

- **pdfrx**, which was measured in Milestone 0. Its own cache settings are kept, because plain pages had no late frames with them, neither text nor scans.
- **The screen knows only `ReaderEngine`.** The title, the scroll bar and the contents pane work through it, so EPUB, MOBI and AZW3 can bring their own engine in Milestone 5.
- **Highlights and ink** have a marked place in `PdfReaderEngine`, where Milestone 2 draws them.

**Reading**

- **One column of equally wide pages**, at most 780 px. The zoom a book asks for is ignored: the user chose one.
- **The place** is the point at the middle of the window, plus the zoom if it was changed. It is kept per device in `book_local`, is never synced and needed no migration. It is saved at most once a second, and on leaving.
- **Dark theme.** Text pages take the dark paper and ink. Pictures and scanned pages keep their colours, so a scan stays light.
- **Light theme.** Pages keep the white of the file.
- **Nothing marks a book as finished yet.** The spec does not say what does.
- **On a phone a book still opens its details first**, where `read` is.

**Screen**

- **A scroll bar** at the right edge, which the approved screen lacks. It fades with the words, and shows the page number while it is held.
- **Contents on the left**, because notes will stand on the right. On a phone they fill the screen. `+` and `–` open and close a part, and the current entry is underlined. An entry becomes the current one when its heading reaches the upper third of the window.
- **The footer gains `smaller`, `larger` and `whole page`** on wide screens, and `back to page 12` after a jump.
- **Selecting text by touch waits for Milestone 2**, because nothing could be done with the selection.

**Links**

- Links inside a book work, whether they name a page, a named place or an action.
- Only `http`, `https` and `mailto` addresses open, outside the app. Links to files and programs do nothing, because books are untrusted.
- Addresses that are only printed, not linked, are not guessed. That would read the text of every page scrolled past.
- On cropped pages a link may land slightly off, because pdfrx does not say how much was cropped.

**Tests**

- `test/reader` reads a PDF built in code, drawn by the real PDFium.
- `integration_test` drives the running app through import, a link, the contents, the scroll bar and coming back. CI runs it on Windows.
- **Playwright and CDP** cannot see into this screen, because Flutter draws it without a browser. They would fit an EPUB reader that uses WebView2, in Milestone 5.

**Date.** 2026-12-27
