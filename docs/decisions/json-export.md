# Exporting the notes of a book as JSON

`more` > `export json` in the library writes what is marked in one book, for scripts and other programs. It is a copy to take away: the app does not read it back, and **it is not the synced file format**, which is unchanged.

```json
{
  "format": "scholion-book-notes",
  "version": 1,
  "exported_at": "2026-12-27T20:00:00Z",
  "book": { "id", "title", "authors", "year", "series", "format", "tags", "topics", "link" },
  "annotations": [{ "id", "kind", "color", "page", "text", "note", "created_at", "link", "anchor", "strokes" }],
  "linked_notes": [{ "id", "title", "body", "tags", "created_at", "cites" }]
}
```

- `annotations` follow the order of the book. `kind` is `highlight`, `note` or `ink`.
- `page` starts at 1 and is null in an e-book, whose pages only the open book can count. `anchor` says where the words are, as in docs/SPEC.md, 3.3.
- `strokes` are only there for ink, in fractions of the page.
- `note` and `body` are Markdown. In `body`, `[[id|title]]` links to another linked note.
- `linked_notes` are those that cite something in this book. `cites` has the ids of the annotations.
- `link` opens the place in the app.
- A new field does not change `version`. Renaming or removing one does.

The Markdown export has the same highlights, notes and linked notes, for PDFs and e-books, without ids, colours and dates. Of handwriting it only says that it is there.
