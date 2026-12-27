# Scholion Reader

*A scholion is a note written in the margin.*

[![CI](https://github.com/aelena/scholion/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/aelena/scholion/actions/workflows/ci.yml?query=branch%3Amain)
[![Licence: GPL-3.0-or-later](https://img.shields.io/badge/licence-GPL--3.0--or--later-blue)](LICENSE)
[![Status: pre-alpha](https://img.shields.io/badge/status-pre--alpha-orange)](#status)
[![Flutter 3.50.4](https://img.shields.io/badge/Flutter-3.50.4-02569B?logo=flutter)](https://flutter.dev)
[![Platforms: Windows, Android, iPad preview](https://img.shields.io/badge/platforms-Windows%20%7C%20Android%20%7C%20iPad%20preview-lightgrey)](#try-a-development-build)

A quiet, local-first app for reading PDFs and EPUBs, annotating them by hand or keyboard, and turning highlights into linked notes. For Windows and Android, with an iPad preview.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="test/ui/goldens/library_wide_dark.png">
  <img src="test/ui/goldens/library_wide_light.png" alt="The library screen: filters on the left, a list of books in the middle, and the selected book's details and highlights on the right">
</picture>

*The library screen, shown with sample books.*

## Status

Scholion is in early development and is not ready for everyday use. There are no releases yet. The `main` branch imports, edits and searches books, opens PDF, EPUB, MOBI and AZW3 books for reading, keeps highlights and notes in them and pen ink in PDFs, and links notes of your own, which can be exported as Markdown; copies of PDFs with annotations and sync are not built yet. The build order is in [docs/MILESTONES.md](docs/MILESTONES.md).

## Planned features

- **Read** PDF, EPUB, MOBI and AZW3.
- **Annotate** with highlights, Markdown notes and, on PDFs, pen ink. Your original book files are never modified.
- **Connect ideas** in a built-in Zettelkasten, with links and backlinks between notes and the passages behind them.
- **Work offline.** Everything works without a network connection, and there is no Scholion server.
- **Sync** between devices through your own OneDrive.
- **Ask an AI, if you want to**, with your own key or a local Ollama model. Nothing is sent unless you ask.
- **Take your notes with you** as Markdown, or as a PDF copy with the annotations drawn in.

The full scope, including what is left out of the first version, is in the [specification](docs/SPEC.md).

## Architecture

Everything runs and is kept on your device. The app is built in layers, each using only those below it.

```mermaid
flowchart TB
  reader(["<b>You</b>"])

  subgraph app["Scholion Reader, on your device"]
    subgraph ui["Screens"]
      libui["<b>Library</b>"]
      epubui["<b>Reader</b><br/>EPUB, MOBI, AZW3"]
      readui["<b>Reader</b><br/>PDF"]
      notesui["<b>Linked notes</b>"]
      graphui["<b>Graph of ideas</b>"]
    end
    subgraph features["Features"]
      books["<b>Books</b><br/>import, search, resume"]
      marks["<b>Highlights</b><br/>notes, undo"]
      zettels["<b>Zettelkasten</b><br/>links, backlinks, export"]
      sync["<b>Sync</b>"]
      ai["<b>AI help</b>"]
    end
    subgraph data["Data"]
      repos["<b>Repositories</b><br/>one transaction per change"]
      db[("<b>SQLite</b><br/>library, search,<br/>upload queue")]
      files[("<b>Book files</b><br/>copies, never changed")]
    end
  end

  subgraph outside["Outside the app, all optional"]
    md["<b>Other notes apps</b><br/>Markdown"]
    onedrive["<b>Your OneDrive</b>"]
    llm["<b>Your AI provider</b><br/>or local Ollama"]
  end

  reader --> ui
  libui --> books
  epubui --> books
  readui --> books
  readui -.-> marks
  readui -.-> ai
  notesui -.-> zettels
  graphui -.-> zettels
  books --> repos
  marks -.-> repos
  zettels -.-> repos
  sync -.-> repos
  repos --> db
  books --> files
  sync -.-> onedrive
  ai -.-> llm
  zettels -.-> md
  db ~~~ md
  db ~~~ onedrive
  db ~~~ llm

  classDef built fill:#f7f6f3,stroke:#1c1b19,color:#1c1b19
  classDef review fill:#ecd9a3,stroke:#8a4b2f,color:#1c1b19,stroke-width:2px
  classDef planned fill:#e4e6e9,stroke:#5c5a55,color:#3a3835,stroke-dasharray:5 4
  class reader,libui,readui,books,repos,db,files built
  class epubui,notesui,marks,zettels,md review
  class graphui,sync,ai,onedrive,llm planned
  style app fill:none,stroke:#8a867e
  style ui fill:none,stroke:#8a867e
  style features fill:none,stroke:#8a867e
  style data fill:none,stroke:#8a867e
  style outside fill:none,stroke:#8a867e
```

*Light boxes with a solid border are built. Yellow boxes are written and in review. Grey boxes with a dashed border are planned.*

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) has the detailed diagrams: context, containers, components, the logical view, and the main operations step by step.

## Try a development build

Each successful [CI run on `main`](https://github.com/aelena/scholion/actions/workflows/ci.yml?query=branch%3Amain) keeps its builds under **Artifacts** for a limited time. You need to be signed in to GitHub to download them.

| Platform | Artifact | Notes |
|---|---|---|
| Windows 10 or 11 | `scholion-windows` | Unzip and run the `.exe` |
| Android | `scholion-android-debug` | A debug APK to sideload |
| iPad | `scholion-ipad-unsigned` | Unsigned; see [installing on the iPad](docs/RUNNING.md#installing-on-the-ipad-for-free) |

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
