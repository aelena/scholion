# Scholion Reader

*A scholion is a note written in the margin.*

[![CI](https://github.com/aelena/scholion/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/aelena/scholion/actions/workflows/ci.yml?query=branch%3Amain)
[![Licence: GPL-3.0-or-later](https://img.shields.io/badge/licence-GPL--3.0--or--later-blue)](LICENSE)
[![Status: alpha](https://img.shields.io/badge/status-alpha-orange)](#status)
[![Flutter 3.50.4](https://img.shields.io/badge/Flutter-3.50.4-02569B?logo=flutter)](https://flutter.dev)
[![Platforms: Windows, Android, iPad preview](https://img.shields.io/badge/platforms-Windows%20%7C%20Android%20%7C%20iPad%20preview-lightgrey)](#try-a-development-build)

A quiet, local-first app for reading PDFs and EPUBs, annotating them by hand or keyboard, and turning highlights into linked notes. For Windows and Android, with an iPad preview.

## Main features

What works today on the `main` branch:

- **A library of your own books.** Import files or, on Windows, whole folders. Edit the details, and search and filter by author, topic, tag and format.
- **Projects.** Gather the books you are working with, and write on the project's own page, with quotes and links.
- **A reader for EPUB, MOBI and AZW3** with contents, links and find, your own text size, letters and spacing, and dark pages. Scripts in a book never run, and nothing in it reaches the network.
- **A PDF reader** with contents, links, find, zoom and dark pages. It opens each book where you left it.
- **Highlights and notes** in four colours, with undo and a list of everything you marked, which you can search.
- **Pen ink** on PDF pages, with pressure, five colours, a slider for the width and an eraser. On Windows, its words can be copied as text.
- **Linked notes.** Press `link a note` or type `[[` to link notes, see what links back, and cite passages that open in the book.
- **Browsing like a box of cards.** Go through your notes by theme, by book or in sequence, and continue a line of thought from note to note.
- **A graph of ideas.** Gather quotes from different books into themes, follow a shared quote from one theme to the next, and see how your notes support or contradict each other.
- **Export** of a PDF copy with your annotations in it, of a book's highlights and notes as Markdown or JSON, and of all your linked notes as Markdown, with links that lead back to the highlight.
- **Offline and private.** There is no Scholion server, and your original book files are never changed.

Still to come: sync through your own OneDrive, and optional AI help. See [what is coming next](#coming-next).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="test/ui/goldens/library_wide_dark.png">
  <img src="test/ui/goldens/library_wide_light.png" alt="The library screen: filters on the left, a list of books in the middle, and the selected book's details and highlights on the right">
</picture>

*The library screen, shown with sample books.*

## Status

Scholion is in early development and is not ready for everyday use. The [first alpha](https://github.com/aelena/scholion/releases/tag/v0.1.0-alpha.1), for Windows, is for trying out. The `main` branch imports, edits and searches books, opens PDF, EPUB, MOBI and AZW3 books for reading, keeps highlights and notes in them and pen ink in PDFs, exports them as PDF and Markdown, and links notes of your own, which it shows as a graph of ideas; sync is not built yet. The build order is in [docs/MILESTONES.md](docs/MILESTONES.md).

## Goals for the first version

Not all of this is built yet; the [main features](#main-features) above are.

- **Read** PDF, EPUB, MOBI and AZW3.
- **Annotate** with highlights, Markdown notes and, on PDFs, pen ink. Your original book files are never modified.
- **Connect ideas** in a built-in Zettelkasten, with links and backlinks between notes and the passages behind them, and a graph of the themes that join your books.
- **Work offline.** Everything works without a network connection, and there is no Scholion server.
- **Sync** between devices through your own OneDrive.
- **Ask an AI, if you want to**, with your own key or a local Ollama model. Nothing is sent unless you ask.
- **Take your notes with you** as Markdown, or as a PDF copy with the annotations drawn in.

The full scope, including what is left out of the first version, is in the [specification](docs/SPEC.md).

## Changelog

The main changes, newest first. They are listed by the day they reached `main`.

### Coming next

Not in `main` yet.

- **In review:** links from other programs that open a PDF at a page, or an e-book at a few words, and offer to add a book that is only on the computer ([#39](https://github.com/aelena/scholion/pull/39))
- **Planned:** sync through OneDrive, then AI help

### 30 December 2026

**Added**

- The [first alpha](https://github.com/aelena/scholion/releases/tag/v0.1.0-alpha.1), a Windows download, with links to its files on the website ([#34](https://github.com/aelena/scholion/pull/34))
- The website in Spanish, with a toggle between the two languages ([#34](https://github.com/aelena/scholion/pull/34))
- On the website, leaving an email address to hear when the app is ready ([#33](https://github.com/aelena/scholion/pull/33))
- On Windows, copying the words of handwriting ([#27](https://github.com/aelena/scholion/pull/27))
- Opening a book from the notes on it, at the page of a highlight ([#31](https://github.com/aelena/scholion/pull/31))

### 28 December 2026

**Added**

- Counts and pages in long lists of notes, and a search in a book's own highlights and notes ([#30](https://github.com/aelena/scholion/pull/30))
- A website for the app, ready to be published, with a privacy page and a contact link ([#29](https://github.com/aelena/scholion/pull/29))

### 27 December 2026

**Added**

- Browsing notes by theme, by book and in sequence, and `continue` for the next note in a line of thought ([#24](https://github.com/aelena/scholion/pull/24))
- Exporting a book's highlights and notes as JSON, with the linked notes that cite the book in that and the Markdown file ([#25](https://github.com/aelena/scholion/pull/25))
- Projects, which group books and have a page of their own ([#23](https://github.com/aelena/scholion/pull/23))
- A notepad for longer thoughts on a highlight, and Markdown that shows as you write it ([#21](https://github.com/aelena/scholion/pull/21))
- Pen colours, a slider for the width and a visible eraser ([#22](https://github.com/aelena/scholion/pull/22))
- Typing straight into the note of a highlight, and seeing it where the passage is cited ([#22](https://github.com/aelena/scholion/pull/22))
- Reading EPUB, MOBI and AZW3 books, with highlights, notes and text settings ([#20](https://github.com/aelena/scholion/pull/20))
- A graph of ideas, which joins quotes from different books by theme, with named links between notes ([#17](https://github.com/aelena/scholion/pull/17))
- Exporting a PDF copy with annotations or the notes as Markdown, and deleting books ([#19](https://github.com/aelena/scholion/pull/19))
- Writing on PDF pages with a pen, with pressure, an eraser and undo ([#15](https://github.com/aelena/scholion/pull/15))
- Linked notes with `[[` links and backlinks, notes beside their book, Markdown export and `scholion://` links ([#12](https://github.com/aelena/scholion/pull/12))
- Highlights in PDFs, notes on them, undo, and a list of notes ([#10](https://github.com/aelena/scholion/pull/10))
- The PDF reader, with a scroll bar, contents, links, find and resume ([#8](https://github.com/aelena/scholion/pull/8))
- Importing, editing, searching and filtering books ([#6](https://github.com/aelena/scholion/pull/6))
- The app icon ([#9](https://github.com/aelena/scholion/pull/9))
- The app foundations and library screen for Windows, Android and iPad, with automated builds ([#3](https://github.com/aelena/scholion/pull/3))

**Decided and documented**

- foliate-js as the EPUB engine on Windows ([#16](https://github.com/aelena/scholion/pull/16))
- Architecture diagrams in C4 style ([#13](https://github.com/aelena/scholion/pull/13), [#14](https://github.com/aelena/scholion/pull/14))
- The design of the graph of ideas ([#11](https://github.com/aelena/scholion/pull/11))
- Trials of the pen, large PDFs, EPUB and OneDrive, with pdfrx chosen for PDFs on Windows ([#4](https://github.com/aelena/scholion/pull/4), [#5](https://github.com/aelena/scholion/pull/5))
- The app's name, its application ID and the GPL-3.0 licence text ([#1](https://github.com/aelena/scholion/pull/1), [#2](https://github.com/aelena/scholion/pull/2))

## Architecture

Everything runs and is kept on your device. The app is built in layers, each using only those below it.

```mermaid
flowchart TB
  reader["You<br/>[Person]"]:::person

  subgraph app["Scholion Reader [Software system], on your device"]
    subgraph ui["Screens"]
      graphui["Graph of ideas<br/>[Component]"]:::component
      notesui["Linked notes<br/>[Component]"]:::component
      readui["Reader<br/>[Component]<br/><i>PDF</i>"]:::component
      epubui["Reader<br/>[Component]<br/><i>EPUB, MOBI, AZW3</i>"]:::component
      libui["Library<br/>[Component]"]:::component
    end
    subgraph features["Features"]
      zettels["Zettelkasten<br/>[Component]<br/><i>links, backlinks, export</i>"]:::component
      marks["Highlights<br/>[Component]<br/><i>notes, undo</i>"]:::component
      sync["Sync<br/>[Component]"]:::component
      books["Books<br/>[Component]<br/><i>import, search, resume</i>"]:::component
      ai["AI help<br/>[Component]"]:::component
    end
    subgraph data["Data"]
      repos["Repositories<br/>[Component]<br/><i>one transaction per change</i>"]:::component
      db[("Library database<br/>[Container: SQLite]<br/><i>library, search,<br/>upload queue</i>")]:::container
      files[("Book folder<br/>[Container: files]<br/><i>copies, never changed</i>")]:::container
    end
  end

  md["Other notes apps<br/>[External]"]:::external
  onedrive["Your OneDrive<br/>[External]"]:::external
  llm["Your AI provider<br/>[External]<br/><i>or a local Ollama</i>"]:::external

  reader --> ui
  graphui --> zettels
  notesui --> zettels
  readui --> marks
  readui --> books
  readui --> ai
  epubui --> books
  libui --> books
  zettels --> repos
  marks --> repos
  sync --> repos
  books --> repos
  books --> files
  repos --> db
  zettels -- "Markdown" --> md
  sync -- "HTTPS" --> onedrive
  ai -- "HTTPS" --> llm
  db ~~~ md
  db ~~~ onedrive
  db ~~~ llm

  class sync,ai,onedrive,llm planned
  classDef person fill:#08427b,stroke:#052e56,color:#fff
  classDef system fill:#1168bd,stroke:#0b4884,color:#fff
  classDef container fill:#438dd5,stroke:#2e6295,color:#fff
  classDef component fill:#85bbf0,stroke:#5d82a8,color:#000
  classDef external fill:#999,stroke:#6b6b6b,color:#fff
  classDef planned stroke-dasharray:5 4,stroke-width:2px
```

*In [C4](https://c4model.com) colours: dark blue for people, blue for containers, light blue for components, grey for external systems. A dashed border marks what is planned.*

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) has the detailed diagrams: context, containers, components, the logical view with the data model, and the main operations step by step.

## Try a development build

Each successful [CI run on `main`](https://github.com/aelena/scholion/actions/workflows/ci.yml?query=branch%3Amain) keeps its builds under **Artifacts** for a limited time. You need to be signed in to GitHub to download them.

| Platform | Artifact | Notes |
|---|---|---|
| Windows 10 or 11 | `scholion-windows` | Unzip and run the `.exe` |
| Android | `scholion-android-debug` | A debug APK to sideload |
| iPad | `scholion-ipad-unsigned` | Unsigned; see [installing on the iPad](docs/RUNNING.md#installing-on-the-ipad-for-free) |

### Keep a backup

There is no sync and no automatic backup yet. On Windows, close the app and copy the folder `%LOCALAPPDATA%\io.github.aelena.scholion\library`, which holds your notes and the app's copies of your books. A new version finds the same library, wherever you unzip it. An older one may refuse to open a library that a newer one has used.

## Build from source

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50.4, the version CI uses, and the Flutter toolchain for your target platform. Android builds use JDK 17.

```sh
git clone https://github.com/aelena/scholion.git
cd scholion
flutter pub get
flutter run
```

To build for one platform:

```sh
flutter build windows --release            # on Windows
flutter build apk --debug                  # Android
flutter build ios --release --no-codesign  # on macOS
```

## Documentation

| Document | Contents |
|---|---|
| [Specification](docs/SPEC.md) | What the app does, its data model and sync rules |
| [Architecture](docs/ARCHITECTURE.md) | Diagrams of the parts and how they work together |
| [Design](docs/DESIGN.md) | How every screen looks |
| [Milestones](docs/MILESTONES.md) | Build order and acceptance checks |
| [Decisions](docs/decisions/) | Choices made along the way, and why |
| [Development workflow](docs/RUNNING.md) | How the project is built with Claude Code |

## Contributing

Bug reports and suggestions are welcome in [Issues](https://github.com/aelena/scholion/issues). Please open an issue before starting a large change, because the scope of each milestone is fixed.

Before opening a pull request, run the checks CI runs:

```sh
dart format lib test
flutter analyze
flutter test
```

Changes to the interface follow the [design](docs/DESIGN.md) and need golden tests in both themes. New dependencies must support Windows, Android and iOS, have a GPL-compatible licence, and be recorded in [dependencies.md](docs/decisions/dependencies.md).

## Licence

Scholion is free software under the GNU General Public License, version 3 or later (`GPL-3.0-or-later`). See [LICENSE](LICENSE) for the full text.

The bundled fonts, Cormorant Garamond, EB Garamond and IBM Plex Mono, are under the SIL Open Font License 1.1. Their licence texts are in [assets/fonts](assets/fonts/).
