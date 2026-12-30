# Releases

**Question.** How does a version reach people, and what happens to their library when they update?

**Choice**

- **Versions** are `0.1.0-alpha.1`, then `-alpha.2`, and so on, in `pubspec.yaml`. The number after `+` goes up by one with each release, because Android needs that.
- **Windows only, as a plain ZIP.** A package for the Microsoft Store is made as well: see [microsoft-store.md](microsoft-store.md). Android and iPad builds are left out until they have been tried by hand.
- **The ZIP holds the build that CI tested.** The `Draft release` workflow, started by hand on `main`, takes the Windows build that CI made from that commit, adds a SHA-256 file and makes a draft with the notes in `docs/releases/`. It refuses when the tests or the Windows build failed. It never publishes: the owner does, on GitHub, and only then is the tag made.
- **The app is not signed.** Windows warns about it, and Smart App Control may block it with no exception for one app. A certificate costs money, so this is open until after the alpha.

**Updating a library**

- The library is in `%LOCALAPPDATA%\io.github.aelena.scholion`, apart from the app, so a new version finds it. One that was started by the app from the Microsoft Store is in `%USERPROFILE%\Scholion`, and is found there too.
- Libraries written by the code of pull requests 10, 12, 15 and 20 were opened with the code of 27 December. Book, highlight, comment, linked notes, citation and search were all there. `test/data/library_update_test.dart` keeps checking this for each earlier database version.
- An older version refuses a library with a newer database, and says so.
- There is no automatic copy before an update, so the notes ask for a backup.

**To make a release**

1. Set the version in `pubspec.yaml`, write `docs/releases/<version>.md` and merge.
2. When CI on `main` is done, run `Draft release` under Actions.
3. Download the ZIP from the draft and try it on Windows.
4. Publish the draft.

**Date.** 2026-12-27
