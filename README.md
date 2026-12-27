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

Scholion is in early development and is not ready for everyday use. There are no releases yet. The `main` branch imports, edits and searches books, opens PDFs for reading and keeps highlights, notes and pen ink in them, and links notes of your own, which can be exported as Markdown, and shows them as a graph of ideas; copies of PDFs with annotations, other formats and sync are not built yet. The build order is in [docs/MILESTONES.md](docs/MILESTONES.md).

## Planned features

- **Read** PDF first, then EPUB, MOBI and AZW3.
- **Annotate** with highlights, Markdown notes and, on PDFs, pen ink. Your original book files are never modified.
- **Connect ideas** in a built-in Zettelkasten, with links and backlinks between notes and the passages behind them, and a graph of the themes that join your books.
- **Work offline.** Everything works without a network connection, and there is no Scholion server.
- **Sync** between devices through your own OneDrive.
- **Ask an AI, if you want to**, with your own key or a local Ollama model. Nothing is sent unless you ask.
- **Take your notes with you** as Markdown, or as a PDF copy with the annotations drawn in.

The full scope, including what is left out of the first version, is in the [specification](docs/SPEC.md).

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

  class epubui,sync,ai,onedrive,llm planned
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
