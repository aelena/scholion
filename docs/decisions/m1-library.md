# Milestone 1: the library

Points the spec, the schema and the design leave open. Each is easy to reverse. The synced file format is unchanged.

**Files**

- **Metadata is read by our own Dart code**, not by a PDF engine, because the PDF decision is still open. It reads the title, authors, page count (PDF), year and series (EPUB, MOBI, AZW3 where present). It was compared with pypdf on 136 sample PDFs from other projects. When the reader arrives, its engine can replace this.
- **What counts as damaged.** A PDF with no way to its pages, an EPUB without its contents list, a MOBI cut short. Damage inside a page is not noticed until the book is opened.
- **Copy-protected EPUB and MOBI files are left out**, with that reason. PDFs that ask for a password are imported.
- **No year from PDFs.** They only record when the file was made.
- **EPUB subjects are not imported as tags.** Shops fill them with dozens of categories, which would bury the user's own.
- **Titles left by software**, such as `Microsoft Word - draft.doc`, are replaced by the file name.
- **Folders can be imported on Windows only.** Android and iPadOS hand over single files. Any number can be chosen at once.
- **On Windows the library is in `%LOCALAPPDATA%\io.github.aelena.scholion`.** The usual folder is named after the display name, which may change, and would then look empty.

**Database**

- `002_local_state.sql` adds a table for the device ID and clock and a page count per device, and rebuilds the search index with word beginnings and a table that says which book each entry belongs to. With 50,000 annotations that made the slowest search several times faster. Milestones 2 and 4 add their entries through `LibraryDatabase.index`. Page counts are not synced, because `meta.json` has no field for them.
- Edits do not wait for the disk to confirm each one (`synchronous = NORMAL`), so a slow disk cannot hold up the interface. If the app crashes nothing is lost. A power cut can lose the last few changes but cannot damage the library. Revisit for ink in Milestone 2.
- Upload rows are queued from now on, and wait for Milestone 3.

**Screens**

- **The column of filters gains formats and authors.** Authors open as a list of their own, because a large library has thousands. Topics and tags show twelve, then `more`. Formats appear once there are two.
- **Pressing a book on a phone opens its details**, where `edit` is. The approved screen goes straight to the reader. Revisit when the reader exists.
- **`more` is left out of a book's details** until it has something to offer. The approved screen shows it, but in the first Windows trial a word that does nothing looked broken. It returns with deleting books, in Milestone 2.
- **Editing** is one dialog on wide screens and a full page on a phone.
- **Books are listed by title**, ignoring accents. The approved screen seems to list recently read books first, which has no meaning until books can be opened.
- **Search** covers titles, authors, series, tags, topics, highlights and notes. Every word must match the start of a word.

**Date.** 2026-12-27
