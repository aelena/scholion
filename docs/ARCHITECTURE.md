# Architecture

How Scholion is put together, from the outside in. The diagrams follow the levels of the [C4 model](https://c4model.com): context, containers, components. After them come the logical view and the main operations step by step.

This page describes. The [specification](SPEC.md) and the [decisions](decisions/) decide, and win where they differ.

- [What exists today](#what-exists-today)
- [Context](#context): Scholion and the world around it
- [Containers](#containers): the parts that run or hold data
- [Components](#components): the code inside the app
- [Logical view](#logical-view): layers, and how reading becomes linked notes
- [Main operations](#main-operations): sequence diagrams

## What exists today

Colour and border say how far each part is. A dashed arrow touches something that is not on `main` yet.

```mermaid
flowchart LR
  a["Built<br/>on the main branch"]
  b["In review<br/>written, in an open pull request"]
  c["Planned<br/>not on main or in review"]
  a ~~~ b ~~~ c
  classDef built fill:#f7f6f3,stroke:#1c1b19,color:#1c1b19
  classDef review fill:#ecd9a3,stroke:#8a4b2f,color:#1c1b19,stroke-width:2px
  classDef planned fill:#e4e6e9,stroke:#5c5a55,color:#3a3835,stroke-dasharray:5 4
  class a built
  class b review
  class c planned
```

| Part | State | Where |
|---|---|---|
| Import, edit, search and filter books | Built | Milestone 1 |
| Read PDFs, resume where you left off | Built | Milestone 1 |
| Highlights and notes in a PDF, undo | In review | [#10](https://github.com/aelena/scholion/pull/10), Milestone 2 |
| Linked notes, backlinks, Markdown export, `scholion://` links | In review | [#12](https://github.com/aelena/scholion/pull/12), Milestone 4 |
| Pen ink on PDFs | Built | Milestone 2 |
| PDF copy with annotations, deleting books | Planned | Milestone 2 |
| Sync through OneDrive | Planned | Milestone 3. The queue of changes to upload is already kept |
| Graph of ideas | Planned | Design in review: [#11](https://github.com/aelena/scholion/pull/11) |
| Read EPUB, MOBI and AZW3, with highlights and notes | In review | Milestone 5 |
| AI help | Planned | Milestone 6 |

**Keeping this page true.** A pull request that finishes a part moves it in this table, in the `class` lines of the diagrams here and in the README, and makes its arrows solid.

## Context

There is no Scholion server. The app works alone on the device, and everything outside the box is optional.

```mermaid
flowchart TB
  reader(["<b>Reader</b><br/>[person]<br/>reads, marks, writes notes"])
  app["<b>Scholion Reader</b><br/>[Flutter app]<br/>Windows, Android, iPad preview"]
  files["<b>Book files</b><br/>[on the device]<br/>only read, never changed"]
  browser["<b>System browser</b><br/>[external]<br/>opens web links from books"]
  notesapp["<b>Other notes apps</b><br/>[external]<br/>open the exported Markdown"]
  onedrive["<b>The reader's OneDrive</b><br/>[external]<br/>carries changes between devices"]
  ai["<b>AI provider</b><br/>[external, or Ollama on the reader's network]<br/>uses the reader's own key"]

  reader -->|uses| app
  app -->|copies in| files
  app -->|hands over web links| browser
  app -.->|exports notes| notesapp
  notesapp -.->|"scholion:// links"| app
  app -.->|syncs files over HTTPS| onedrive
  app -.->|asks, only when told to| ai

  classDef built fill:#f7f6f3,stroke:#1c1b19,color:#1c1b19
  classDef review fill:#ecd9a3,stroke:#8a4b2f,color:#1c1b19,stroke-width:2px
  classDef planned fill:#e4e6e9,stroke:#5c5a55,color:#3a3835,stroke-dasharray:5 4
  class reader,app,files,browser built
  class notesapp review
  class onedrive,ai planned
```

## Containers

The parts that run, or hold data, on one device.

```mermaid
flowchart TB
  reader(["<b>Reader</b><br/>[person]"])

  subgraph device["One device"]
    app["<b>App</b><br/>[Flutter and Dart]<br/>screens, features, repositories"]
    pdfium["<b>PDF engine</b><br/>[pdfrx, PDFium]<br/>draws pages, finds words"]
    web["<b>E-book reader</b><br/>[foliate-js in a WebView]<br/>no book scripts, no network"]
    db[("<b>Library database</b><br/>[SQLite with FTS5]<br/>books, notes, search, upload queue")]
    books[("<b>Book folder</b><br/>[files]<br/>the app's own copies")]
    keys[("<b>Secure storage</b><br/>[platform keychain]<br/>sign-in tokens and AI keys")]
  end

  onedrive["<b>OneDrive</b><br/>[Microsoft Graph]"]
  ai["<b>AI provider</b><br/>[HTTPS or local Ollama]"]

  reader --> app
  app --> pdfium
  app -->|reads, writes| db
  app -->|copies books in| books
  pdfium -->|reads| books
  app -->|serves books| web
  app -.-> keys
  app -.->|syncs| onedrive
  app -.->|asks| ai

  classDef built fill:#f7f6f3,stroke:#1c1b19,color:#1c1b19
  classDef review fill:#ecd9a3,stroke:#8a4b2f,color:#1c1b19,stroke-width:2px
  classDef planned fill:#e4e6e9,stroke:#5c5a55,color:#3a3835,stroke-dasharray:5 4
  class reader,app,pdfium,db,books built
  class web review
  class keys,onedrive,ai planned
  style device fill:none,stroke:#8a867e
```

## Components

The code inside the app. Names are classes in `lib/`, except the planned ones, which have no code yet.

### Library and reading

```mermaid
flowchart TB
  subgraph ui["ui/"]
    home["<b>LibraryHome</b><br/>opens the library, file dialogs,<br/>moves between screens"]
    libscreen["<b>LibraryScreen</b><br/>list, filters, details, editing"]
    readscreen["<b>ReaderScreen</b><br/>page, contents, find, footer"]
    engine{{"<b>ReaderEngine</b><br/>[interface]"}}
    pdf["<b>PdfReaderEngine</b><br/>pdfrx"]
    epub["<b>EbookReaderEngine</b><br/>foliate-js"]
  end
  subgraph features["features/"]
    libctl["<b>LibraryController</b><br/>books, import, search"]
    session["<b>ReadingSession</b><br/>one opened book"]
    bookserver["<b>BookServer</b><br/>hands one e-book to the web view,<br/>on this device only"]
  end
  subgraph data["data/"]
    bookrepo["<b>BookRepository</b><br/>details, position, search"]
    bookfiles["<b>BookFiles</b><br/>checks, hashes and copies books<br/>on another isolate"]
    formats["<b>formats/</b><br/>reads PDF, EPUB and MOBI metadata"]
    database["<b>LibraryDatabase</b><br/>migrations, transactions,<br/>search index, upload queue"]
  end

  home --> libscreen
  home --> readscreen
  home --> libctl
  readscreen --> session
  readscreen --> engine
  pdf -->|implements| engine
  epub -->|implements| engine
  epub --> bookserver
  libctl -->|creates| session
  libctl --> bookrepo
  libctl --> bookfiles
  bookfiles --> formats
  bookrepo --> database

  classDef built fill:#f7f6f3,stroke:#1c1b19,color:#1c1b19
  classDef review fill:#ecd9a3,stroke:#8a4b2f,color:#1c1b19,stroke-width:2px
  classDef planned fill:#e4e6e9,stroke:#5c5a55,color:#3a3835,stroke-dasharray:5 4
  class home,libscreen,readscreen,engine,pdf,libctl,session,bookrepo,bookfiles,formats,database built
  class epub,bookserver review
  style ui fill:none,stroke:#8a867e
  style features fill:none,stroke:#8a867e
  style data fill:none,stroke:#8a867e
```

`ReaderScreen` knows only the `ReaderEngine` interface, so PDFs and e-books share one screen. How e-books are shown safely is in [m5-e-books.md](decisions/m5-e-books.md).

### Highlights, linked notes, sync and AI

```mermaid
flowchart TB
  subgraph ui["ui/"]
    readscreen["<b>ReaderScreen</b>"]
    notesscreen["<b>NotesScreen</b><br/>list, search, one note"]
    graphview["<b>Graph of ideas</b>"]
  end
  subgraph features["features/"]
    annctl["<b>AnnotationsController</b><br/>one book's highlights, undo"]
    notesctl["<b>NotesController</b><br/>notes, links, suggestions"]
    export["<b>linked_notes_export</b><br/>Markdown files or a ZIP"]
    sync["<b>Sync</b><br/>pull, merge, push"]
    llm["<b>AI help</b>"]
  end
  subgraph data["data/"]
    annrepo["<b>AnnotationRepository</b>"]
    zrepo["<b>ZettelRepository</b><br/>notes and their edges"]
    database["<b>LibraryDatabase</b>"]
  end
  subgraph providers["providers/"]
    storage{{"<b>StorageProvider</b><br/>[interface]<br/>OneDrive first"}}
    llmprov{{"<b>LlmProvider</b><br/>[interface]<br/>cloud or Ollama"}}
  end

  readscreen -.-> annctl
  readscreen -.-> notesctl
  notesscreen -.-> notesctl
  graphview -.-> notesctl
  annctl -.-> annrepo
  notesctl -.-> zrepo
  notesctl -.-> export
  annrepo -.->|removes citations of<br/>deleted highlights| zrepo
  annrepo -.-> database
  zrepo -.-> database
  sync -.-> database
  sync -.-> storage
  readscreen -.-> llm
  llm -.-> llmprov

  classDef built fill:#f7f6f3,stroke:#1c1b19,color:#1c1b19
  classDef review fill:#ecd9a3,stroke:#8a4b2f,color:#1c1b19,stroke-width:2px
  classDef planned fill:#e4e6e9,stroke:#5c5a55,color:#3a3835,stroke-dasharray:5 4
  class readscreen,database built
  class notesscreen,annctl,notesctl,export,annrepo,zrepo review
  class graphview,sync,llm,storage,llmprov planned
  style ui fill:none,stroke:#8a867e
  style features fill:none,stroke:#8a867e
  style data fill:none,stroke:#8a867e
  style providers fill:none,stroke:#8a867e
```

## Logical view

### Layers

What each layer is responsible for. A layer uses only those below it.

```mermaid
flowchart TB
  l1["<b>Screens</b> · ui/<br/>show and take input, look defined in design/tokens.dart"]
  l2["<b>Features</b> · features/<br/>what the reader can do: library, reading, annotations, notes, export, sync, AI"]
  l3["<b>Data</b> · data/<br/>the only place that changes the library: repositories, database, book files"]
  l4["<b>Providers</b> · providers/<br/>the only place that reaches a service: storage, AI"]
  l1 --> l2 --> l3 -.-> l4

  classDef built fill:#f7f6f3,stroke:#1c1b19,color:#1c1b19
  classDef planned fill:#e4e6e9,stroke:#5c5a55,color:#3a3835,stroke-dasharray:5 4
  class l1,l2,l3 built
  class l4 planned
```

Three rules hold everywhere:

1. **One transaction per change.** A repository writes the row, the search index and the upload queue together, or nothing. What stays on one device, such as the reading position, skips the queue.
2. **One owner per fact.** A note owns its citations and links. The `edges` table and the search index are derived, never synced, and can be rebuilt.
3. **Nothing waits for the network.** Changes are queued, and sync works through the queue later.

### From reading to linked notes

How the library and the Zettelkasten form one system.

```mermaid
flowchart LR
  subgraph lib["Library"]
    book["<b>Book</b><br/>title, authors, tags, topics"]
  end
  subgraph read["Reader"]
    mark["<b>Highlight</b><br/>a passage, with an optional note"]
    ink["<b>Pen ink</b><br/>PDF only"]
  end
  subgraph zk["Zettelkasten"]
    note["<b>Linked note</b><br/>one idea, in the reader's words"]
    theme["<b>Theme</b><br/>a note tagged theme"]
    edges[("<b>edges</b><br/>derived from the notes")]
    graphview["<b>Graph of ideas</b><br/>a second view of the notes"]
  end
  subgraph out["Taken elsewhere"]
    md["<b>Markdown files</b><br/>cited passages link<br/>back into the reader"]
    pdfcopy["<b>PDF copy</b><br/>annotations drawn in"]
  end

  book -.->|is marked with| mark
  book -->|is drawn on with| ink
  note -.->|cites| mark
  note -.->|supports, contradicts, extends,<br/>example of, related| note
  theme -.->|gathers| mark
  note -.->|gives| edges
  edges -.->|draws| graphview
  theme -.->|is a| note
  note -.->|export| md
  mark -.-> pdfcopy
  ink -.-> pdfcopy

  classDef built fill:#f7f6f3,stroke:#1c1b19,color:#1c1b19
  classDef review fill:#ecd9a3,stroke:#8a4b2f,color:#1c1b19,stroke-width:2px
  classDef planned fill:#e4e6e9,stroke:#5c5a55,color:#3a3835,stroke-dasharray:5 4
  class book,ink built
  class mark,note,edges,md review
  class theme,graphview,pdfcopy planned
  style lib fill:none,stroke:#8a867e
  style read fill:none,stroke:#8a867e
  style zk fill:none,stroke:#8a867e
  style out fill:none,stroke:#8a867e
```

## Main operations

### Import books

**Built.** The book's ID comes from its content, so the same file is the same book on every device.

```mermaid
sequenceDiagram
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

### Open and read a book

**Built** for PDF.

```mermaid
sequenceDiagram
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

### Highlight a passage and undo a deletion

**In review:** [#10](https://github.com/aelena/scholion/pull/10), with the citations from [#12](https://github.com/aelena/scholion/pull/12).

```mermaid
sequenceDiagram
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

### Turn a highlight into a linked note

**In review:** [#12](https://github.com/aelena/scholion/pull/12).

```mermaid
sequenceDiagram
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

### Export notes and come back by link

**In review:** [#12](https://github.com/aelena/scholion/pull/12).

```mermaid
sequenceDiagram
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

### Sync through OneDrive

**Planned:** Milestone 3. The full rules are in [section 6 of the specification](SPEC.md#6-sync).

```mermaid
sequenceDiagram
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

### Ask an AI

**Planned:** Milestone 6. Nothing is sent unless the reader asks.

```mermaid
sequenceDiagram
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
