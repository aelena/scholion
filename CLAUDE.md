# Scholion

A local-first reading, annotation and Zettelkasten app for Windows and Android, with an iPad preview build. Flutter, GPL-3.0-or-later. The app is called Scholion Reader and its application ID is `io.github.aelena.scholion` (see `docs/decisions/app-name-and-id.md`). Keep the display name in one constant, because the name may still change before release.

## Read before coding
- `docs/SPEC.md`: what the app does, data model, sync rules. Section 9 lists what is out of scope.
- `docs/DESIGN.md`: how it looks. Binding for every screen.
- `docs/MILESTONES.md`: build order and acceptance checks. Work on the current milestone only.
- `docs/decisions/`: spike results and decisions. These override the spec where they differ.

## Rules
1. The app is fully usable offline. No UI action waits on the network.
2. All colours, type sizes and spacing come from `lib/design/tokens.dart`. No literals in widgets, no default Material look.
3. Every user-data write goes through a repository class that updates the row, the search index and the sync outbox in one SQLite transaction.
4. Database changes are numbered migrations. Never edit a migration that has reached `main`.
5. Source book files are never modified. Annotations live outside the book.
6. Secrets go in platform secure storage only: never in SQLite, synced JSON, logs or the repo.
7. Books are untrusted input. EPUB content runs no scripts and reaches no network.
8. New dependency: check it supports Windows, Android AND iOS and is GPL-compatible, then add it to `docs/decisions/dependencies.md`.
9. If the spec is wrong or silent, write a short note in `docs/decisions/`, take the simplest reversible option and say so in the PR. Stop and ask before changing the synced file format.

## Commands
- `flutter analyze` and `flutter test`: must pass before every PR
- `flutter build apk --debug`: runs in the cloud
- Windows and iPad builds: GitHub Actions (`windows-latest`, `macos-latest`), not possible in the Linux cloud VM
- iPad: `flutter build ios --release --no-codesign`, then zip `Runner.app` inside a `Payload/` folder as `.ipa`. Never add Apple credentials to CI
- UI changes: add or update golden tests in both themes, and attach the images to the PR

## Done means
Acceptance checks pass, tests cover the new behaviour, CI is green on all platforms, and anything needing real hardware is listed in the PR under "Check by hand".

## Keep the README current
Every pull request that adds or changes something a reader would notice, or settles a main decision, also updates `README.md`:
- **Changelog:** add one plain line with the pull request's link under the day it is expected to merge, newest first, and remove its entry from "Coming next". Add the link once the pull request has a number, and correct the day if it merges later. Leave out small fixes.
- **Main features:** list only what works on `main` once the pull request merges. Anything else goes under "Coming next", marked as in review, in progress or planned.
