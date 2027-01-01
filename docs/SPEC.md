# Scholion: specification v3

Status: ready for Milestone 0. Supersedes the v2 seed; section 10 lists what changed and why.

## 1. Product

An installed, local-first app for deep reading: annotate by keyboard, touch or pen, then turn highlights into linked permanent notes. It replaces Calibre as a place to read and think, not as a format converter or device manager.

| Decision | Value |
|---|---|
| Platforms, v1 | Windows 10/11, and Android tablets and phones |
| Preview from M0 | iPad, as an unsigned build the owner installs with a free Apple ID. It is the only pen tablet available until an Android one is bought |
| Later | App Store release, iPhone layout polish, Linux, macOS. Avoid choices that block them |
| Main format | PDF |
| Second format | EPUB, plus MOBI and AZW3 through the same reader |
| First sync provider | OneDrive |
| Licence | GPL-3.0-or-later |
| Server | None. Devices talk directly to OneDrive and to the user's LLM provider |

**Name.** *Scholion* (Greek, plural *scholia*): a short explanatory note in the margin of a text. The display name is *Scholion Reader*. The application ID is `io.github.aelena.scholion`, and it is permanent once published. Both were chosen by the owner: see `docs/decisions/app-name-and-id.md`.

## 2. Architecture

Flutter and Dart throughout. There is no Rust in v1: nothing in the v1 scope needs it.

| Concern | Choice | Note |
|---|---|---|
| Database | SQLite with FTS5 | `docs/schema/001_init.sql` |
| PDF | `pdfrx` (MIT, PDFium) | Highlights and ink painted by Flutter per page |
| EPUB, MOBI, AZW3 | `foliate-js` (MIT) in `flutter_inappwebview` | Vendored at a pinned commit, because its API is unstable |
| Secrets | `flutter_secure_storage` | |
| OneDrive | Microsoft Graph over HTTPS, OAuth 2.0 with PKCE | Public client, no client secret |

Layers, each depending only on those below it:

    ui/          screens and widgets, tokens from design/
    features/    library, reading, annotations, zettels, sync, llm
    data/        repositories, SQLite, file store, outbox
    providers/   StorageProvider and LlmProvider implementations

Both readers implement one `ReaderEngine` interface: open, go to anchor, current anchor, selection events, show highlights. Annotation code never knows which engine is in use.

**Why a WebView for EPUB only.** EPUB is HTML, so a browser engine is the right renderer. foliate-js draws highlights inside the web page itself, so they cannot lag behind scrolling. Freehand ink is PDF-only in v1, because reflowing text has no stable coordinates to ink on.

**EPUB safety.** Serve book content from a private origin with a Content Security Policy that allows only the app's own scripts. Block all outside requests. Links open in the system browser after a tap.

## 3. Data model

### 3.1 Identity
- `book_id` = `bk_` + the first 26 characters of the lowercase base32 SHA-256 of the original file. Two devices importing the same file offline get the same ID, so there is nothing to merge.
- Annotation and zettel IDs are `ann_` and `z_` + ULID.
- `updated_hlc` is a hybrid logical clock that sorts as text: `2026-12-27T08:54:00.000Z-0001-devA` (UTC milliseconds, 4-digit hex counter, device ID).

### 3.2 One owner per fact

| Fact | Owned by | Derived locally |
|---|---|---|
| Title, authors, tags | Book `meta.json` | Search index |
| Highlight, note, anchor | Annotation JSON | Search index |
| Zettel to highlight citation | Zettel JSON `sources` | `edges` rows |
| Zettel to zettel link | Zettel JSON `links` | `edges` rows, backlinks |
| Book in a project | Zettel JSON `links` | `edges` rows |

Annotations do not list the zettels citing them; that comes from `edges`. The `edges` and `search_fts` tables can be rebuilt at any time and are never synced.

### 3.3 Synced files

    books/{book_id}/file.{ext}                  original, never changes
    books/{book_id}/meta.json
    annotations/{book_id}/{annotation_id}.json
    ink/{book_id}/{annotation_id}.json.gz
    zettels/{zettel_id}.json
    tombstones/{device_id}.json                 written only by that device
    devices/{device_id}.json                    name, last_sync_hlc

Every JSON file carries `schema_version`. A client meeting a newer version keeps the file untouched and asks the user to update. Unknown fields are preserved on write.

**Book metadata**

```json
{
  "schema_version": 3,
  "book_id": "bk_t6dnbamijr6wlgrp5kqmkwwqcw",
  "sha256": "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  "format": "pdf",
  "title": "How to Take Smart Notes",
  "authors": ["Sönke Ahrens"],
  "year": 2017,
  "series": null,
  "tags": ["pkm", "writing"],
  "topics": ["zettelkasten", "research-workflow"],
  "updated_hlc": "2026-12-27T08:54:00.000Z-0001-devA"
}
```

**Annotation**

```json
{
  "schema_version": 3,
  "id": "ann_01JG3QK4X8M2N7PABCDEFGHJKM",
  "book_id": "bk_t6dnbamijr6wlgrp5kqmkwwqcw",
  "kind": "highlight",
  "text": "Example highlighted passage.",
  "note_md": "Compare with evergreen notes.",
  "llm_enrichment": null,
  "color": "ochre",
  "anchor": {
    "type": "pdf",
    "page_index": 41,
    "char_start": 318,
    "char_end": 346,
    "rects": [{ "x": 0.142, "y": 0.311, "w": 0.715, "h": 0.024 }],
    "quote": { "prefix": "text just before ", "suffix": " text just after" }
  },
  "ink_ref": null,
  "created_at": "2026-12-27T08:54:00Z",
  "updated_hlc": "2026-12-27T08:54:00.000Z-0002-devA"
}
```

- `kind`: `highlight`, `note` or `ink`.
- `color` is a name from DESIGN.md, not a hex value, so each theme can render it legibly.
- `llm_enrichment`, when present: `{ "body_md", "provider", "model", "created_at" }`.
- An EPUB anchor is `{ "type": "epub", "cfi", "quote" }`. If the CFI fails to resolve, search for the quote. If that fails too, list the annotation as "unplaced" and never drop it.

**PDF coordinates.** `page_index` starts at 0. Rects and ink are fractions of the page's crop box at rotation 0, origin top left. View rotation is applied only when drawing.

**Ink payload** (gzipped)

```json
{
  "schema_version": 3,
  "strokes": [
    { "tool": "pen", "color": "ink", "width": 0.0021,
      "points": [[0.4120, 0.2210, 0.53, 0], [0.4131, 0.2214, 0.58, 8]] }
  ]
}
```

Each point is x, y, pressure (0 to 1) and milliseconds since the stroke began. `width` is a fraction of page width. One ink annotation holds the strokes written on one page with pauses under two seconds.

**Zettel**

```json
{
  "schema_version": 3,
  "id": "z_01JG3QK5B1C3D4EFGHJKMNPQRS",
  "title": "One idea per note",
  "body_md": "Small notes are easier to link.",
  "tags": ["writing"],
  "sources": [
    { "annotation_id": "ann_01JG3QK4X8M2N7PABCDEFGHJKM", "book_id": "bk_t6dnbamijr6wlgrp5kqmkwwqcw" }
  ],
  "links": [{ "to": "z_01JG3QK6C2D4E5FGHJKMNPQRST", "relation": "extends" }],
  "auto_created": false,
  "created_at": "2026-12-27T08:54:00Z",
  "updated_hlc": "2026-12-27T08:54:00.000Z-0003-devA"
}
```

Relations: `supports`, `contradicts`, `extends`, `example_of`, `related`.

A zettel with the tag `project` holds books. Each is a link whose `to` is a `book_id`, with the relation `related`: see `docs/decisions/projects.md`.

## 4. Features

**Library.** Import files or folders. Detect duplicates by hash. Read embedded metadata and let the user correct it. Search titles, notes and highlights. Filter by tag, topic, author, format and "on this device". Group books into projects. Books known from sync but not downloaded appear normally and download on open.

**Reading.** Resume at the last position. Outline, in-book search, page jump, zoom and fit modes. Night mode for PDF. Position is stored per device and not synced in v1.

**Annotating.** Select text, then one tap or key to highlight. Add a Markdown note. Draw with a pen; a finger scrolls while a pen draws. Undo and redo. A side list shows a book's annotations and jumps to each. Export a PDF copy with highlights and ink drawn in, and export notes as Markdown.

**Zettelkasten.** Built into the app. Create a note from a highlight, link notes with `[[`, see backlinks, read and write side by side on wide screens. Export as Markdown with YAML front matter. Deep link: `scholion://open?book={book_id}&ann={annotation_id}`, or `&page={number}` for a page of a PDF and `&find={words}` for a place in an e-book. With `&file={path}` the app offers to add a book that it does not have.

**AI help, with the user's own key.** OpenAI-compatible, Anthropic, Gemini or local Ollama.
- Look up a term: sends the selection, the surrounding paragraph, and the book's title and authors.
- Explore a topic: also sends related highlights and notes found by local search.
- Keep the result as `llm_enrichment` or as a draft zettel, always marked as AI-generated and never mixed into `note_md`.
- Before the first request to a provider, show exactly what will be sent. Every request has a "what was sent" view. Nothing is sent without a user action.

## 5. Deletion

**Annotation.** In one transaction: delete the row and search entry, remove its citation from every citing zettel, and queue the updated zettels, a tombstone and the file deletes. Offer Undo for 10 seconds, and start uploading only once that ends. Zettels survive with the citation removed. If a zettel has `auto_created: true`, no user edits and no other links, ask whether to delete it too.

**Book.** Two separate actions, worded differently:
- *Remove from this device* deletes only the local file. Notes stay.
- *Delete everywhere* removes the file, metadata, annotations and ink on all devices after a confirmation showing the number of annotations. Zettels survive with those citations removed, and projects without the book.

## 6. Sync

### 6.1 Provider interface

    listChanges(cursor) -> changes, nextCursor
    get(path) / getRange(path, start, end)
    put(path, bytes, ifMatch?) -> etag, or Conflict
    delete(path)

`listChanges` replaces plain prefix listing: with thousands of small annotation files, listing everything each time is too slow. Providers without a change feed implement it by listing and comparing etags.

### 6.2 One sync run
1. Pull changes since the cursor. Apply tombstones first, then other files.
2. Push the outbox in this order: book files, metadata, ink, annotations, zettels, tombstones, deletes.
3. Save the cursor only after everything it covers is applied.

A tombstone is always uploaded before its file is deleted. If the app dies in between, the delete still completes. All operations are safe to repeat. Failures retry with exponential backoff and honour `Retry-After`.

### 6.3 Conflicts
- Every overwrite sends the last known etag. On a mismatch, fetch, merge and retry.
- Compare fields with the last synced version. If only one side changed a field, take that side. If both did, the later `updated_hlc` wins.
- Exception: a zettel's `sources`, `links` and `tags` merge item by item against the last synced version, so additions from both sides are kept.
- Exception: `note_md` and `body_md` are never silently lost. If both sides changed, keep both texts separated by a marked line, and flag the note.
- An edit newer than a deletion restores the item. Otherwise deletion wins.

### 6.4 Tombstones and long absences
Tombstones hold `{ id, kind, book_id, deleted_hlc }` and are kept for 180 days. A device away longer does a full resync: anything it had previously synced that is now missing remotely is deleted locally, and only unsent outbox items are uploaded. This stops an old laptop from bringing deleted notes back.

### 6.5 OneDrive
- Preferred permission: `Files.ReadWrite.AppFolder`, which confines the app to its own folder. Microsoft's documentation does not list this scope for change queries, and there is a report of large uploads failing under it, so M0 tests both. Fallback: `Files.ReadWrite` in a folder the user picks.
- Large files use a resumable upload session.
- Item IDs and etags are cached in `remote_items`.
- Sign-in uses the system browser: loopback redirect on Windows, app redirect on Android and iPad. The account is a personal one.
- Book files upload only on Wi-Fi by default on tablets and phones.

## 7. Schema
The numbered files in `docs/schema/` are the source of truth. The app runs them as its migrations.

## 8. Quality targets

Measured in release builds on the owner's own devices. M0 records a baseline, and targets may be revised there with evidence.

| What | Target |
|---|---|
| Cold start to usable library, 5,000 books | under 2 s |
| Open a 500-page PDF to first page | under 1 s |
| Library search, 50,000 annotations | under 100 ms |
| Scrolling and zooming a PDF | no visible stutter |
| Pen stroke | feels attached to the nib; pressure works on every platform |
| Ink after a crash | at most the current stroke lost |

Accessibility: text contrast at least 4.5:1, full keyboard use on Windows, screen-reader labels on all controls, touch targets at least 48 dp, layout holds at 200% text size.

## 9. Not in v1
S3, Azure Blob and Google Drive; DjVu; ink on EPUB; Goodreads CSV; Open Library lookup; web version; App Store, macOS and Linux releases; Calibre library import; sharing or multiple users. FB2, CBZ, DRM removal and format conversion are not planned at all.

## 10. Changes from v2

| v2 said | v3 says | Reason |
|---|---|---|
| Convert MOBI and AZW3 with Epub3Kindle | Read them directly with foliate-js | Epub3-Kindle converts EPUB *to* Kindle formats, the wrong direction |
| `flutter_readium` for EPUB | foliate-js in a WebView | flutter_readium has no Windows support |
| Rust core from the start | No Rust in v1 | Only DjVu needed it, and DjVu is deferred |
| Random `book_id`, unique hash | ID derived from the hash | Two devices importing one book offline would have collided |
| Links stored in annotations, zettels and `edges` | Zettel file owns them | Three copies would drift, and zettel-to-zettel links had no synced home |
| Delete the file, then write the tombstone | Tombstone first | A crash in between could resurrect the note |
| 90-day tombstones only | 180 days plus full resync rule | A device away longer would re-upload deleted notes |
| No conflict rule | Section 6.3 | Offline edits on two devices would have overwritten each other |
| Book deletion not covered | Section 5 | |
| Hex highlight colours | Named colours | One hex cannot suit both themes |
| Clean-room rule for Calibre | GPL-3.0-or-later project | Compatible with Calibre's GPLv3; still no bundled `ebook-convert` |
