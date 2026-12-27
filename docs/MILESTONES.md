# Milestones

One at a time. Each ends with something the owner can install and use. "By hand" checks need the owner's devices.

## M0. Foundations and risk checks
Run as one session, not in parallel. Later work depends on the answers.

Build: Flutter project for Windows, Android and iOS, CI (analyze, test, debug APK, Windows build and unsigned iPad `.ipa` as downloadable artifacts), design tokens, bundled fonts, and the library screen in both themes with sample data, matching `docs/design/`.

Answer four questions with throwaway code in `spikes/`, and record each in `docs/decisions/`:

| Spike | Question | If it fails |
|---|---|---|
| Pen | Do pressure and smooth strokes work on the owner's Windows pen and on the iPad with Apple Pencil? Repeat on Android once a tablet is bought, before M2 is signed off. Windows pen support was added to Flutter in 2026, and its reviewers had no hardware to test it | Small native plugin for pen input |
| PDF | Does pdfrx handle a 1,000-page and a large scanned PDF with overlays while zooming? | Tune caching, then consider alternatives |
| EPUB | Does foliate-js work inside flutter_inappwebview on Windows, Android (emulator) and iPad: selection, CFI, highlights, an AZW3 file, scripts blocked? | Report options before M5 |
| OneDrive | Under the app-folder scope, do change queries and a 100 MB resumable upload work on a personal account? | `Files.ReadWrite` with a chosen folder |

Confirm with the owner: the final name and the application ID.

Done when: CI is green, all four decisions are written, and the owner has approved how the library screen looks on a real device. **Stop here for review.**

## M1. Library and PDF reading
Import, duplicate detection, metadata editing, search, filters, PDF reader, resume position.

- [ ] Importing 200 files keeps the UI responsive; a corrupt file gives a clear message and does not stop the rest
- [ ] Importing the same file twice creates one book
- [ ] 5,000 generated books meet the start and search targets
- [ ] By hand: read a real book for 20 minutes on Windows and on the iPad

## M2. Annotations and ink
Highlights, notes, pen ink, undo, annotation list, annotation and book deletion, PDF and Markdown export.

- [ ] Anchors land correctly on rotated, cropped and two-column PDFs (golden tests)
- [ ] Killing the app mid-writing loses at most the current stroke
- [ ] The exported PDF shows highlights and ink in another viewer; the source file's hash is unchanged
- [ ] By hand: a page of handwriting on each device; palm and finger do not draw

## M3. OneDrive sync
Sign-in, outbox, pull and push, conflicts, tombstones, download on open, sync status.

- [ ] A simulator runs two or more devices against a fake provider with random edits, deletes, crashes and reordering. All devices end identical and no note text is lost
- [ ] A device away for more than 180 days does not resurrect deletions
- [ ] Two devices that each add a quote, link or tag to the same note while offline keep both
- [ ] Throttling and expired sign-in recover without losing changes
- [ ] By hand: annotate on the tablet offline, reconnect, see it on Windows

## M4. Zettelkasten
Notes, `[[` links, backlinks, notes from highlights, split view, Markdown export, deep links.

- [ ] Rebuilding `edges` from zettel files gives the same result as normal use
- [ ] Deleting a cited highlight keeps the zettel and removes the citation
- [ ] The Markdown export opens with working links in another notes app

## M4b. Graph of ideas
Themes as tagged notes, the graph and its list, named links between notes, linking a highlight to a theme, offline suggestions. See `docs/decisions/graph-of-ideas.md`. The `ask` suggestions come with M6.

- [ ] The graph drawn after rebuilding `edges` is the same as before, with every quote in the same place
- [ ] A quote in two themes joins them, and leads from one to the other
- [ ] Links between notes show their relation and direction, and changing one in the graph changes it in the note
- [ ] Everything in the graph can be reached and changed from the list with the keyboard alone
- [ ] With 50 themes and 5,000 quotes the graph opens without visible stutter

## M5. EPUB, MOBI and AZW3
foliate-js reader behind `ReaderEngine`, typography settings, highlights and notes.

- [ ] Highlights stay on the same words after changing font size, on every platform
- [ ] A test book with scripts and remote images runs nothing and requests nothing
- [ ] A broken CFI falls back to the quote, then to "unplaced"

## M6. AI help
Provider settings, term lookup, topic exploration, saved results, "what was sent" view.

- [ ] No key appears in logs, database or synced files (automated scan)
- [ ] No request happens without a user action
- [ ] Works with one cloud provider and with Ollama

## Later, in rough order
Calibre library import (read `metadata.db` and copy the books, never write to the Calibre folder), S3-compatible storage, DjVu through `djvu-rs`, Open Library metadata, Goodreads CSV, Azure Blob, Google Drive, Apple and Linux releases.

**Ideas kept for later.** `link a note` could also find highlights and the comments on them, so that a passage can be cited from the note and not only from the book. Left out for now, because the list would get too busy.

**Small features, to be built together.** A splash screen, an about page, a choice of light or dark, a reading style that is soft on the eyes, and free libraries such as Project Gutenberg to browse and import from.

**Later still.** Importing someone else's exported notes, then reading together in pairs or small groups, which needs a server. Notes on all of these are in `docs/decisions/ideas-for-later.md`.
