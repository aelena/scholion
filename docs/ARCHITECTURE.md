# Architecture

Views of Scholion, from the outside in: system context, containers and components (C4 levels 1 to 3), the logical view, and the main operations as sequences. Each part is **built** or **planned**. The [milestones](MILESTONES.md) say when the planned parts arrive.

This page describes. The [specification](SPEC.md) and the [decisions](decisions/) decide, and win where they differ.

- [How to read the C4 views](#how-to-read-the-c4-views)
- [What exists today](#what-exists-today)
- [1. System context (C4 level 1)](#1-system-context-c4-level-1)
- [2. Containers (C4 level 2)](#2-containers-c4-level-2)
- [3. Components: library and reading (C4 level 3)](#3-components-library-and-reading-c4-level-3)
- [4. Components: highlights, notes, sync and AI (C4 level 3)](#4-components-highlights-notes-sync-and-ai-c4-level-3)
- [5. Logical view: layers and their dependencies](#5-logical-view-layers-and-their-dependencies)
- [6. Logical view: from reading to linked notes](#6-logical-view-from-reading-to-linked-notes)
- [7. Logical view: data model](#7-logical-view-data-model)
- [8. Sequence: import books](#8-sequence-import-books)
- [9. Sequence: open and read a book](#9-sequence-open-and-read-a-book)
- [10. Sequence: highlight a passage and undo a deletion](#10-sequence-highlight-a-passage-and-undo-a-deletion)
- [11. Sequence: turn a highlight into a linked note](#11-sequence-turn-a-highlight-into-a-linked-note)
- [12. Sequence: export notes and come back by link](#12-sequence-export-notes-and-come-back-by-link)
- [13. Sequence: sync through OneDrive](#13-sequence-sync-through-onedrive)
- [14. Sequence: ask an AI](#14-sequence-ask-an-ai)

## How to read the C4 views

The C4 views (sections 1 to 4) use C4 notation on Mermaid flowcharts, because Mermaid's own C4 diagrams are still experimental. Dark blue is for people, blue for this system and its containers, light blue for components, grey for external systems. A **dashed border** marks something planned, not built yet. Each box says `[kind: technology]`.

## What exists today

| Part | State | Where |
|---|---|---|
| Import, edit, search and filter books | Built | Milestone 1 |
| Read PDFs, resume where you left off | Built | Milestone 1 |
| Highlights and notes in a PDF, undo | Built | Milestone 2 |
| Linked notes, backlinks, Markdown export, `scholion://` links | Built | Milestone 4 |
| Graph of ideas: themes, named links, offline suggestions | Built | Milestone 4b |
| Pen ink on PDFs | Built | Milestone 2 |
| Words of handwriting copied as text, on Windows | Built | Milestone 2 |
| PDF copy with annotations, notes of a book as Markdown or JSON, deleting books | Built | Milestone 2 |
| Sync through OneDrive | Planned | Milestone 3. The queue of changes to upload is already kept |
| Read EPUB, MOBI and AZW3, with highlights and notes | Built | Milestone 5 |
| AI help | Planned | Milestone 6 |

**Keeping this page true.** A pull request that builds a planned part moves it in this table and takes it out of the `planned` line of each diagram, here and in the README.

## 1. System context (C4 level 1)

There is no Scholion server. The app works alone on the device, and every external system is optional.

```mermaid
flowchart TB
  reader["Reader<br/>[Person]<br/><i>Reads, marks passages,<br/>writes linked notes</i>"]:::person

  app["<b>Scholion Reader</b><br/>[Software system]<br/><i>Reads books, keeps highlights and notes,<br/>and links them, all on the device</i>"]:::system

  files["Book files<br/>[Files on the device]<br/><i>The originals, never changed</i>"]:::external
  browser["System browser<br/>[External system]<br/><i>Web pages that books link to</i>"]:::external
  notesapp["Other notes apps<br/>[External system]<br/><i>Any app that reads Markdown</i>"]:::external
  onedrive["OneDrive<br/>[External system]<br/><i>The reader's own account,<br/>carries changes between devices</i>"]:::external
  ai["AI provider<br/>[External system]<br/><i>With the reader's own key,<br/>or a local Ollama</i>"]:::external

  reader -- "reads, marks, writes" --> app
  app -- "copies in" --> files
  app -- "opens web links" --> browser
  app -- "exports notes<br/>[Markdown]" --> notesapp
  notesapp -- "opens a passage<br/>[scholion:// link]" --> app
  app -- "syncs files<br/>[Microsoft Graph, HTTPS]" --> onedrive
  app -- "asks, only when told to<br/>[HTTPS]" --> ai

  class onedrive,ai planned
  classDef person fill:#08427b,stroke:#052e56,color:#fff
  classDef system fill:#1168bd,stroke:#0b4884,color:#fff
  classDef container fill:#438dd5,stroke:#2e6295,color:#fff
  classDef component fill:#85bbf0,stroke:#5d82a8,color:#000
  classDef external fill:#999,stroke:#6b6b6b,color:#fff
  classDef planned stroke-dasharray:5 4,stroke-width:2px
```

## 2. Containers (C4 level 2)

What runs, or holds data, on one device.

```mermaid
flowchart TB
  reader["Reader<br/>[Person]"]:::person

  subgraph device["Scholion Reader [Software system], on one device"]
    direction TB
    app["App<br/>[Container: Flutter, Dart]<br/><i>Screens, features, repositories</i>"]:::container
    pdfium["PDF engine<br/>[Container: pdfrx, PDFium]<br/><i>Draws pages, finds words</i>"]:::container
    web["E-book reader<br/>[Container: foliate-js in a WebView]<br/><i>No book scripts, no network</i>"]:::container
    db[("Library database<br/>[Container: SQLite, FTS5]<br/><i>Books, highlights, notes,<br/>search, upload queue</i>")]:::container
    books[("Book folder<br/>[Container: files]<br/><i>The app's own copies</i>")]:::container
    keys[("Secure storage<br/>[Container: platform keychain]<br/><i>Sign-in tokens, AI keys</i>")]:::container
  end

  onedrive["OneDrive<br/>[External]"]:::external
  ai["AI provider<br/>[External]"]:::external

  reader -- "uses" --> app
  app -- "shows PDFs" --> pdfium
  app -- "serves books<br/>[private address]" --> web
  app -- "reads, writes [SQL]" --> db
  app -- "copies books in" --> books
  pdfium -- "reads" --> books
  app -- "reads secrets" --> keys
  app -- "syncs" --> onedrive
  app -- "asks" --> ai

  class keys,onedrive,ai planned
  classDef person fill:#08427b,stroke:#052e56,color:#fff
  classDef system fill:#1168bd,stroke:#0b4884,color:#fff
  classDef container fill:#438dd5,stroke:#2e6295,color:#fff
  classDef component fill:#85bbf0,stroke:#5d82a8,color:#000
  classDef external fill:#999,stroke:#6b6b6b,color:#fff
  classDef planned stroke-dasharray:5 4,stroke-width:2px
```

Built: the app, the PDF engine, the e-book reader, the database and the book folder.

## 3. Components: library and reading (C4 level 3)

Names are classes in `lib/`. `ReaderScreen` knows only the `ReaderEngine` interface, so PDFs and e-books share one screen. How e-books are shown safely is in [m5-e-books.md](decisions/m5-e-books.md).

```mermaid
flowchart TB
  subgraph app["App [Container: Flutter, Dart]"]
    direction TB
    home["LibraryHome<br/>[Component: ui/library]<br/><i>opens the library, file dialogs,<br/>moves between screens</i>"]:::component
    libscreen["LibraryScreen<br/>[Component: ui/library]<br/><i>list, filters, details, editing</i>"]:::component
    readscreen["ReaderScreen<br/>[Component: ui/reader]<br/><i>page, contents, find, footer</i>"]:::component
    engine["ReaderEngine<br/>[Component: interface, ui/reader]<br/><i>what a screen needs from any book</i>"]:::component
    pdf["PdfReaderEngine<br/>[Component: ui/reader/pdf]<br/><i>PDF</i>"]:::component
    epub["EbookReaderEngine<br/>[Component: ui/reader/ebook]<br/><i>EPUB, MOBI, AZW3</i>"]:::component
    bookserver["BookServer<br/>[Component: features/reading]<br/><i>hands one e-book to the web view,<br/>on this device only</i>"]:::component
    libctl["LibraryController<br/>[Component: features/library]<br/><i>books, import, search</i>"]:::component
    session["ReadingSession<br/>[Component: features/reading]<br/><i>one opened book</i>"]:::component
    bookrepo["BookRepository<br/>[Component: data]<br/><i>details, position, search</i>"]:::component
    bookfiles["BookFiles<br/>[Component: data]<br/><i>checks, hashes and copies books,<br/>reads their metadata</i>"]:::component
    database["LibraryDatabase<br/>[Component: data]<br/><i>migrations, transactions,<br/>search index, upload queue</i>"]:::component
  end

  pdfium["PDF engine<br/>[Container]"]:::container
  web["E-book reader<br/>[Container]"]:::container
  db[("Library database<br/>[Container]")]:::container
  books[("Book folder<br/>[Container]")]:::container

  home --> libscreen
  home --> readscreen
  home --> libctl
  readscreen --> session
  readscreen --> engine
  pdf -- "implements" --> engine
  epub -- "implements" --> engine
  libctl -- "creates" --> session
  libctl --> bookrepo
  libctl --> bookfiles
  bookrepo --> database
  pdf --> pdfium
  epub --> bookserver
  bookserver --> web
  database -- "SQL" --> db
  bookfiles -- "copies" --> books

  classDef person fill:#08427b,stroke:#052e56,color:#fff
  classDef system fill:#1168bd,stroke:#0b4884,color:#fff
  classDef container fill:#438dd5,stroke:#2e6295,color:#fff
  classDef component fill:#85bbf0,stroke:#5d82a8,color:#000
  classDef external fill:#999,stroke:#6b6b6b,color:#fff
  classDef planned stroke-dasharray:5 4,stroke-width:2px
```

## 4. Components: highlights, notes, sync and AI (C4 level 3)

The planned components have no code yet, so their names may change.

```mermaid
flowchart TB
  subgraph app["App [Container: Flutter, Dart]"]
    direction TB
    graphview["Graph of ideas<br/>[Component: ui]<br/><i>a second view of the notes</i>"]:::component
    notesscreen["NotesScreen<br/>[Component: ui/notes]<br/><i>list, search, one note</i>"]:::component
    readscreen["ReaderScreen<br/>[Component: ui/reader]"]:::component
    notesctl["NotesController<br/>[Component: features/zettels]<br/><i>notes, links, suggestions</i>"]:::component
    annctl["AnnotationsController<br/>[Component: features/annotations]<br/><i>one book's highlights, undo</i>"]:::component
    llm["AI help<br/>[Component: features]<br/><i>shows what is sent</i>"]:::component
    export["linked_notes_export<br/>[Component: features/export]<br/><i>Markdown files or a ZIP</i>"]:::component
    zrepo["ZettelRepository<br/>[Component: data]<br/><i>notes and their edges</i>"]:::component
    annrepo["AnnotationRepository<br/>[Component: data]<br/><i>highlights, tombstones</i>"]:::component
    sync["Sync<br/>[Component: features]<br/><i>pull, merge, push</i>"]:::component
    database["LibraryDatabase<br/>[Component: data]"]:::component
    storage["StorageProvider<br/>[Component: interface, providers]"]:::component
    llmprov["LlmProvider<br/>[Component: interface, providers]"]:::component
  end

  db[("Library database<br/>[Container]")]:::container
  onedrive["OneDrive<br/>[External]"]:::external
  ai["AI provider<br/>[External]"]:::external

  graphview --> notesctl
  notesscreen --> notesctl
  readscreen --> notesctl
  readscreen --> annctl
  readscreen --> llm
  notesctl --> export
  notesctl --> zrepo
  annctl --> annrepo
  annrepo -- "removes citations of<br/>deleted highlights" --> zrepo
  annrepo --> database
  zrepo --> database
  sync --> database
  sync --> storage
  llm --> llmprov
  database -- "SQL" --> db
  storage -- "HTTPS" --> onedrive
  llmprov -- "HTTPS" --> ai

  class llm,sync,storage,llmprov,onedrive,ai planned
  classDef person fill:#08427b,stroke:#052e56,color:#fff
  classDef system fill:#1168bd,stroke:#0b4884,color:#fff
  classDef container fill:#438dd5,stroke:#2e6295,color:#fff
  classDef component fill:#85bbf0,stroke:#5d82a8,color:#000
  classDef external fill:#999,stroke:#6b6b6b,color:#fff
  classDef planned stroke-dasharray:5 4,stroke-width:2px
```

## 5. Logical view: layers and their dependencies

Dependencies point one way: a layer uses only those below it.

```mermaid
flowchart TB
  subgraph ui["ui/"]
    screens["library · reader · notes<br/>built"]
    graphui["graph of ideas"]
    design["design/<br/>colours, type, spacing<br/>built"]
  end
  subgraph features["features/"]
    f1["library · reading · annotations<br/>zettels · export<br/>built"]
    f2["sync · AI help<br/>planned"]
  end
  subgraph data["data/"]
    d1["repositories · database · book files<br/>the only place that changes the library<br/>built"]
  end
  subgraph providers["providers/"]
    p1["StorageProvider · LlmProvider<br/>the only place that reaches a service<br/>planned"]
  end
  screens --> design
  graphui --> design
  screens --> f1
  graphui --> f1
  screens --> f2
  f1 --> d1
  f2 --> d1
  f2 --> p1
```

Three rules hold everywhere:

1. **One transaction per change.** A repository writes the row, the search index and the upload queue together, or nothing. What stays on one device, such as the reading position, skips the queue.
2. **One owner per fact.** A note owns its citations and links. The `edges` table and the search index are derived, never synced, and can be rebuilt.
3. **Nothing waits for the network.** Changes are queued, and sync works through the queue later.

## 6. Logical view: from reading to linked notes

How the library and the Zettelkasten form one system. A theme is an ordinary note with the tag `theme`, and the graph is drawn from the same links. A project is a note with the tag `project`, which links to books.

```mermaid
flowchart LR
  subgraph lib["Library"]
    book["Book<br/>title · authors · tags · topics<br/>built"]
  end
  subgraph read["Reader"]
    mark["Highlight<br/>a passage, with an optional note<br/>built"]
    ink["Pen ink<br/>PDF only<br/>built"]
  end
  subgraph zk["Zettelkasten"]
    note["Linked note<br/>one idea, in the reader's words<br/>built"]
    theme["Theme<br/>a note tagged theme<br/>planned"]
    edges[("edges<br/>derived from the notes<br/>built")]
    graphview["Graph of ideas"]
  end
  subgraph out["Taken elsewhere"]
    md["Markdown files<br/>with links back to the passages<br/>built"]
    pdfcopy["PDF copy<br/>annotations drawn in<br/>built"]
  end

  book -- "is marked with" --> mark
  book -- "is drawn on with" --> ink
  note -- "cites" --> mark
  note -- "supports, contradicts, extends,<br/>example of, related" --> note
  theme -. "is a" .-> note
  theme -. "gathers" .-> mark
  note -- "gives" --> edges
  edges -. "draws" .-> graphview
  note -- "export" --> md
  mark --> pdfcopy
  ink --> pdfcopy
```

## 7. Logical view: data model

The main tables. The numbered files in [docs/schema](schema/) are the source of truth. `EDGES` and the search index are derived and can be rebuilt. `BOOK_LOCAL` stays on the device.

```mermaid
erDiagram
  BOOKS ||--o| BOOK_LOCAL : "on this device"
  BOOKS ||--o{ ANNOTATIONS : "marked with"
  ANNOTATIONS ||--o| INK : "drawn as"
  ZETTELS ||--o{ EDGES : "gives"
  ANNOTATIONS |o--o{ EDGES : "cited by"
  ZETTELS |o--o{ EDGES : "linked by"

  BOOKS {
    text book_id PK "from the file's hash"
    text sha256
    text format "pdf, epub, mobi, azw3"
    text title
    text authors_json
    text tags_json
    text topics_json
    text updated_hlc
  }
  BOOK_LOCAL {
    text book_id PK, FK
    text local_path "empty when not downloaded"
    text position_json
    int page_count
  }
  ANNOTATIONS {
    text id PK
    text book_id FK
    text kind "highlight, note, ink"
    text text
    text note_md
    text color
    text anchor_json "place in the book"
    text updated_hlc
  }
  INK {
    text annotation_id PK, FK
    blob payload "strokes, compressed as in the synced file"
  }
  ZETTELS {
    text id PK
    text title
    text body_md
    text tags_json
    text sources_json "cited highlights"
    text links_json "linked notes"
    text updated_hlc
  }
  EDGES {
    text src_id PK, FK "a note"
    text dst_id PK "a highlight or a note"
    text relation PK "cites, supports, extends..."
  }
  SYNC_OUTBOX {
    int seq PK
    text op_type "put, delete"
    text logical_path
    text not_before "time to undo"
  }
  TOMBSTONES {
    text id PK "what was deleted"
    text kind "book, annotation, zettel"
    text deleted_hlc
  }
```

## 8. Sequence: import books

**Built.** The book's ID comes from its content, so the same file is the same book on every device.

```mermaid
sequenceDiagram
  autonumber
  actor R as Reader
  participant H as LibraryHome
  participant C as LibraryController
  participant F as BookFiles
  participant B as BookRepository
  participant D as SQLite

  R->>H: import, and choose files or a folder
  H->>C: importFiles(paths)
  loop each file
    C->>F: stage(path)
    Note over F: On another isolate: check the content,<br/>read metadata, copy and hash
    alt damaged, protected or not a book
      F-->>C: BookException
      Note over C: Report it, go on with the next
    else usable
      F-->>C: staged copy, hash, metadata
      alt already on this device
        C->>F: discard the copy
      else new book
        C->>F: move it to books/{book_id}/
        C->>B: add(book)
        B->>D: one transaction: row, search index, upload queue
      end
    end
    C-->>H: progress
  end
  H-->>R: what was added, known or refused
```

## 9. Sequence: open and read a book

**Built** for PDF.

```mermaid
sequenceDiagram
  autonumber
  actor R as Reader
  participant H as LibraryHome
  participant C as LibraryController
  participant S as ReaderScreen
  participant E as PdfReaderEngine
  participant B as BookRepository

  R->>H: read
  H->>C: read(book)
  C->>B: local file and last position
  C-->>H: ReadingSession
  H->>S: open with the session
  S->>E: open the file at the position
  E-->>R: the page
  loop while reading
    R->>E: scroll, zoom, follow a link
    E-->>S: new place
    S->>B: save the position, at most once a second
    Note over B: Kept per device, never synced
  end
  R->>S: back to the library
  H->>C: refresh(book)
```

## 10. Sequence: highlight a passage and undo a deletion

**Built.**

```mermaid
sequenceDiagram
  autonumber
  actor R as Reader
  participant S as ReaderScreen
  participant E as ReaderEngine
  participant A as AnnotationsController
  participant P as AnnotationRepository
  participant D as SQLite

  R->>E: select words
  E-->>S: the passage and its place in the text
  R->>S: choose a colour
  S->>A: highlight(passages, colour)
  A->>P: apply(saved)
  P->>D: one transaction: row, search index, upload queue
  A-->>S: changed
  S->>E: showMarks

  R->>S: delete the highlight
  S->>A: delete(id)
  A->>P: apply(deleted)
  P->>D: one transaction: remove the row and its citations,<br/>queue tombstone, then file delete, not before 10 s
  opt undo
    R->>S: undo
    S->>A: undo()
    A->>P: apply(saved, cited)
    P->>D: put back row and citations, take back the tombstone
  end
```

## 11. Sequence: turn a highlight into a linked note

**Built.**

```mermaid
sequenceDiagram
  autonumber
  actor R as Reader
  participant S as ReaderScreen
  participant W as Note page
  participant N as NotesController
  participant Z as ZettelRepository
  participant D as SQLite

  R->>S: link, on a highlight
  alt new note
    S->>N: addFrom(highlight)
    N->>Z: add, with the highlight as source
  else existing note
    S->>N: cite(note, highlight)
    N->>Z: cite
  end
  Z->>D: one transaction: note, edges, search index, upload queue
  R->>W: write, and type [[
  W->>N: suggest(words)
  N-->>W: notes with a matching title
  R->>W: pick one
  W->>N: edit(note, text)
  N->>Z: edit
  Note over Z: Links follow the text:<br/>a new mention adds one, the last one gone removes it
  Z->>D: one transaction, as above
  W-->>R: links, and the notes that link back
```

## 12. Sequence: export notes and come back by link

**Built.**

```mermaid
sequenceDiagram
  autonumber
  actor R as Reader
  participant H as LibraryHome
  participant N as NotesController
  participant X as linked_notes_export
  participant O as Another notes app
  participant S as ReaderScreen

  R->>H: export
  H->>N: asFiles()
  N->>X: every note and the passages it cites
  X-->>H: Markdown files with YAML front matter
  H-->>R: a new folder on Windows, a ZIP on Android and iPad
  R->>O: open the files
  R->>O: press a cited passage
  O->>H: scholion://open?book=…&ann=…
  Note over H: Ignore anything but well-formed IDs
  alt the book can be read here
    H->>S: open at the highlight
  else
    H-->>R: say that the book is not in this library
  end
```

## 13. Sequence: sync through OneDrive

**Planned:** Milestone 3. The full rules are in [section 6 of the specification](SPEC.md#6-sync).

```mermaid
sequenceDiagram
  autonumber
  participant D as SQLite
  participant S as Sync
  participant P as StorageProvider
  participant O as OneDrive

  Note over S: Pull
  S->>P: listChanges(cursor)
  P->>O: what changed?
  O-->>S: changes and the next cursor
  S->>D: apply tombstones first, then other files
  S->>D: save the cursor, once all of it is applied
  Note over S: Push
  loop each waiting change, in the order of the specification
    S->>D: next change whose waiting time is over
    S->>P: put(path, bytes, last known etag)
    P->>O: upload
    alt accepted
      O-->>S: new etag
      S->>D: remember it, remove the change from the queue
    else changed by another device
      O-->>S: conflict
      S->>P: get(path)
      Note over S: Merge field by field.<br/>Note text is never lost: both versions are kept
      S->>P: put the merged version
    else no network or too many requests
      Note over S: Keep it in the queue, try later
    end
  end
```

## 14. Sequence: ask an AI

**Planned:** Milestone 6. Nothing is sent unless the reader asks.

```mermaid
sequenceDiagram
  autonumber
  actor R as Reader
  participant S as ReaderScreen
  participant A as AI help
  participant K as Secure storage
  participant L as LlmProvider
  participant Z as Repositories

  R->>S: select words, then ask
  S->>A: selection, paragraph, title and authors
  opt first request to this provider
    A-->>R: exactly what will be sent
    R->>A: agree
  end
  A->>K: the reader's own key
  A->>L: request
  L-->>A: answer
  A-->>R: the answer, and what was sent
  opt keep it
    R->>A: with the highlight, or as a draft note
    A->>Z: save, marked as AI-generated
  end
```
