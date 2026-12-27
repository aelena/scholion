# Ideas for later

**Status.** Ideas only. Nothing here is decided in detail or being built, and it changes neither the first version (docs/SPEC.md, section 9) nor the synced files. Written down on 2026-12-27.

## Small features, to be built together

| Idea | What is there now | What it would add |
|---|---|---|
| Splash screen | The blank launch screens that Flutter provides | The app's mark on `paper`, in both themes, shown only while the app starts. It must never make starting slower |
| About page | Nothing. The licence texts of the fonts and the e-book reader are registered, but no screen shows them | Name, version, licence, link to the source, and those licence texts |
| Light mode | A light and a dark theme that follow the system | A choice of `system`, `light` or `dark`, kept on the device. docs/DESIGN.md already asks for it |
| Reading style that is soft on the eyes | Text size, letters and spacing in e-books, and dark pages | A warm, low-contrast page for reading, for PDFs too if scans stay legible. It needs its own colours in docs/DESIGN.md and `tokens.dart`, with text at 4.5:1 or better and the four highlight colours still distinct |
| Free libraries | Import from files and folders | Search a free library in the app and import a book from it directly |

### Free libraries: what each one offers
Checked on 2026-12-27 from the libraries' own pages. Check again before building.

| Library | For apps | Conditions |
|---|---|---|
| [Project Gutenberg](https://www.gutenberg.org/ebooks/offline_catalogs) | The whole catalogue as CSV (weekly) or RDF (daily). An OPDS feed in XML, which they expect to end in 2027, and an OPDS 2 feed in testing | The OPDS 2 feed needs their agreement. The website is [for people only](https://www.gutenberg.org/policy/robot_access), and automated use can get an address blocked. Commercial use of their name [costs royalties](https://gutenberg.org/policy/permission.html) |
| [Standard Ebooks](https://standardebooks.org/feeds) | New releases as RSS or Atom, open to everyone | The full catalogue, OPDS included, is for their patrons, producers and sponsors. A reader who is one could enter their own access |
| Wikisource | OPDS feeds of finished books, [in English and French](https://phabricator.wikimedia.org/T270387) | None found yet. Whether the feeds still work was not tested |
| Internet Archive | Not settled: no current page describing a feed for apps was found | Look again before building |

**Suggested start.** Project Gutenberg, by downloading its CSV catalogue when the user asks and searching it on the device. That keeps searching offline and does not rest on a feed that is about to end. Ask them first how an app should fetch single books.

**Whatever the library**
- The network is used only when the user asks, and the rest of the app never waits for it.
- A downloaded book goes through the normal import, as untrusted as any other file.
- A book that is free in one country may not be in another, so the screen says so.

## Later still: reading with others

**1. Import someone else's notes.** The counterpart of exporting a book's notes as JSON ([#25](https://github.com/aelena/scholion/pull/25)), and the smaller first step: two readers can exchange files with no server.
- The same file has the same `book_id` on every device, so its highlights fit exactly. Another edition would need matching by the quoted words, with the rest listed as `unplaced`.
- The other reader's notes stay apart from one's own, under their name, and can be hidden or removed together.
- The export does not say who wrote the notes, so it needs a name. Keeping imported notes in sync between one's own devices would probably change the synced files, which needs the owner's agreement first.
- It is a copy of one moment. Importing a newer file should update the earlier one, not double it.

**2. Reading together.** Two people, or a small group, see each other's highlights and notes in the same book as they read.
- This needs a server, or storage they share, with accounts, invitations and privacy rules. Today there is no Scholion server, so it is a project of its own.
- Books are not shared, only notes. Each reader has their own copy.
- What step 1 settles about names, showing two readers' notes on one page and matching editions is needed here too.
