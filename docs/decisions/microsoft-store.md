# The Microsoft Store

**Question.** How does Scholion get into the Microsoft Store, where Microsoft signs it and Windows does not warn about it?

**Choice.** The Windows build that CI tested, packed as an MSIX by `windows/store/pack.ps1`. CI installs the package on a real Windows, tries it and keeps it as the artifact `scholion-store`. The owner uploads it by hand.

**What was tried,** with the package installed on GitHub's Windows machine:

| | Result |
|---|---|
| The library of the ZIP version | Found and used where it is. New books go there too, and all of it stays when the Store app is removed |
| A new library in `%LOCALAPPDATA%` | Windows keeps it in a hidden folder of the package, and **deletes it with the app** |
| `scholion://` links | Go to the open window. The package declares them, so the app does not write them to the registry |
| E-books in WebView2, and reading handwriting | The same tests as for the ZIP version, inside the package |
| Microsoft's App Certification Kit | Passes. Two checks that the kit calls optional fail, about programs that could start others and a compressed list of licences, both parts of Flutter and its plugins |

**Where the library is.** To lose nobody's notes, the Store app starts a new library in `%USERPROFILE%\Scholion`, which Windows leaves alone. Both versions look there first and then in `%LOCALAPPDATA%\io.github.aelena.scholion`, so each finds the other's library. The ZIP version still starts a new one in `%LOCALAPPDATA%`. The first alpha does not know the new place.

- Not `Documents`: OneDrive often syncs it, which can damage an open database.
- Not the `unvirtualizedResources` permission, which would keep `%LOCALAPPDATA%` as it is: Microsoft [means it for games](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/app-capability-declarations) and has [refused it](https://github.com/jobadabra/jobadabra/pull/3680) for a shared data folder.

**The package**

- **Identity.** `windows/store/identity.json` has to match Partner Center, under Product identity. The values are public. Microsoft gives out the name, so it is not the application ID. Until the account exists the file holds test values, and the Store would refuse the package.
- **Version.** The Store wants a first number of at least 1 and a last one of 0, so `0.1.0-alpha.1+1` becomes `1.0.1.0`: the number after the plus sign, which goes up with each release.
- **Permission.** Only `runFullTrust`, which every desktop program needs.
- **Images.** Drawn from the two SVGs in `docs/design/icon/`, the small one up to 32 px.

**Rules of the Store**

- **GPL.** The [developer agreement](https://query.prod.cms.rt.microsoft.com/cms/api/am/binary/RE4OG2b) allows open-source licences and lets the publisher give its own licence, so the listing gives the GPL and links to the source code. Krita and Inkscape, both under the GPL, have been in the Store since 2017. This is a reading of the terms, not legal advice.
- **An alpha.** [The policies](https://learn.microsoft.com/en-us/windows/apps/publish/store-policies) ask for a fully functional product and an honest description, and say nothing about early versions. The suggestion is to offer it to anyone with the link but [leave it out of the Store's search](https://learn.microsoft.com/en-us/windows/apps/publish/publish-your-app/msix/visibility-options) at first. That can be changed later.

**To make a release.** After the steps in [releases.md](releases.md), download `scholion-store` from the same CI run and upload it in Partner Center.

**Date.** 2026-12-30
