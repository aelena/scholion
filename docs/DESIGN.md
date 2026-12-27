# Design

Reference: https://aelena.com/epoje/ in both themes. Quiet, literary, almost empty. The page is paper, the interface is ink, and the book is the only thing with presence.

Values below were read from screenshots of the reference, then darkened or lightened where needed for legibility. The reference's faint greys suit a one-screen site, not an app read for hours.

## Approved screens
The owner approved these on 2026-12-27. Match them; where they differ from the text here, the screens win.
- `design/library-light-dark.png`
- `design/reader-annotating.png`
- `design/reader-undisturbed-dark.png`
- `design/notes-and-phone.png`
- `design/graph-all-themes.png`, `design/graph-one-theme.png`, `design/graph-phone.png`

`design/source/` holds their HTML for exact sizes and spacing. It is a reference to read, not code to ship, and its book data is sample data. The grey surround and file names in the images are not part of the design.

## Principles
1. **Hairlines, not boxes.** Separate with space first, a 1 px line second, a fill never.
2. **Words, not icons.** Actions are lowercase words: `import`, `highlight`, `link`. The owner prefers this strongly: use an icon only when a word truly cannot fit, always with a tooltip, and ask first.
3. **No headings that state the obvious.** A list of notes beside a page needs no title. Give the panel an accessible name for screen readers and show nothing. Keep a visible label only where two lists would otherwise be confused.
4. **Chrome disappears.** While reading, only the page is visible. Controls appear on a tap or mouse move and fade after 3 seconds.
5. **One accent, rarely.** Only for the current selection, focus and errors that need action.
6. **Nothing bounces.** Fades of 150 to 250 ms. No scaling, sliding cards or ripples. Respect the reduced-motion setting.

## Colour

| Token | Light | Dark | Use |
|---|---|---|---|
| `paper` | `#f7f6f3` | `#1a1917` | Background everywhere |
| `ink` | `#1c1b19` | `#e8e6e1` | Main text |
| `inkSoft` | `#5c5a55` | `#aaa69d` | Secondary text |
| `inkFaint` | `#6f6c66` | `#8f8b82` | Hints and counts; the faintest colour allowed for text |
| `line` | `#dddcd8` | `#3a3835` | Dividers |
| `lineStrong` | `#8a867e` | `#7e7d7b` | Input borders |
| `accent` | `#8a4b2f` | `#d09a78` | Focus, selection |

All text tokens reach at least 4.5:1 on `paper`. For flat washes in the interface the screens use ochre `#ecd9a3` (dark `#5e4c20`), selection `#ead2c5` (dark `#5a3a2b`).

Follow the system theme, with a manual override. An optional very faint paper grain is allowed in the library, never behind reading text.

**Highlights** are translucent washes behind text, blended with multiply in light and screen in dark:

| Name | Light | Dark |
|---|---|---|
| `ochre` (default) | `#e3c77a` | `#6b5522` |
| `sage` | `#b5c4a1` | `#45543a` |
| `slate` | `#aebccb` | `#3b4a5a` |
| `rose` | `#dcb3aa` | `#633f38` |

Pen colours. Deeper than the highlights of the same name, so that thin lines can be read on the page:

| Name | Light | Dark |
|---|---|---|
| `ink` (default) | `#2f4560` | `#a9bdd6` |
| `slate` | `#2c6fb0` | `#6fb1f2` |
| `sage` | `#47713a` | `#9cc688` |
| `ochre` | `#96610a` | `#e0b354` |
| `rose` | `#b03a3a` | `#f08f86` |

Verify by eye on a scanned and a born-digital PDF in M2. Colour is never the only signal: the side list also shows each colour's name.

## Type

Bundle the fonts in the app; all are under the SIL Open Font License.

| Role | Face | Size and style |
|---|---|---|
| Screen title | Cormorant Garamond | 32, uppercase, letter spacing 0.12 em |
| Book title in lists | Cormorant Garamond medium | 23, normal case |
| Book title in detail view | Cormorant Garamond | 34, normal case |
| Zettel title | Cormorant Garamond | 44, normal case |
| Notes, filters, body | EB Garamond | 17, line height 1.5 |
| Secondary, hints | EB Garamond italic | 15 |
| Actions | EB Garamond medium | 16, lowercase, letter spacing 0.06 em |
| Counts, pages, dates | IBM Plex Mono | 12 |

Cormorant is too thin for small text: never below 22. Uppercase is for screen titles only.

## Space and shape
Spacing steps: 4, 8, 16, 24, 40, 64. When unsure, use the larger. Corners are square. No shadows. Dialogs are `paper` with a `lineStrong` border over a dimmed background.

## Screens

**Library, wide.** A narrow left column of words (all, reading, unread, tags, topics), then the book list. The default view is a typographic list: title, author in italic, year in mono, one hairline between rows. No cover grid by default, no column headers, no toolbar. Covers are an option, small and slightly desaturated. Selecting a book opens details at the right.

**Library, phone.** The same list, full width. Filters open as a full-screen sheet of words.

**Reader.** Page centred on `paper`. On wake: title above, page number and a hairline progress line below. The annotation list opens at the right on wide screens, and as a bottom sheet on phones.

**Selection.** A single row of words just below the selection, or above it near the bottom of the page, floating without moving the text, with four small colour circles: `note   link   ask   copy`.

**Zettel.** One 65-character column. Title, body, then sources and backlinks as quiet lists beneath a hairline. Side by side with the reader above 1,000 dp.

**Empty states.** One italic sentence and one action. Example: *Nothing here yet.* `import`

## App icon
The S of the library title in `ink` on `paper`, with the `ochre` highlight behind it. Masters are in `design/icon/`. Do not add gradients, shadows or a book.

## What we are avoiding
Calibre's look, specifically: icon toolbars, dense multi-column tables, coloured buttons, tabs within panels, nested settings dialogs, and everything visible at once. Rare actions belong in a command palette (`Ctrl+K`) and the item's own menu.

Reject in review: default Material buttons, cards, chips or floating buttons; ripples; gradients; pure black or white; emoji; more than one accent on a screen.
