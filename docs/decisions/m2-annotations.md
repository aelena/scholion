# Milestone 2: highlights and notes

Points the spec and the design leave open. Each is easy to reverse. The synced file format is unchanged.

**What is stored**

- **One highlight for each page.** An anchor has one `page_index`, so a selection over two pages makes two highlights. They are made, and undone, in one step.
- **`rects` has one entry for each line**, as high as the letters on it. The app draws it a tenth of a line height larger.
- **`char_start` and `char_end` count in the text as pdfrx delivers it.** Another version may count differently, so drawing uses `rects`. The file of a book never changes, and neither do they.
- **`text` and `quote` are made readable**: no line breaks, and words split between two lines are put together. Words that really have a hyphen there lose it.
- **A note is always on a highlight.** Pressing `note` highlights first, in the colour used last. The kind `note` is read, shown in the list and never written yet.
- **Citations** in zettels are not removed yet when a highlight is deleted, because there are no zettels before Milestone 4. It has a check for this.

**Undo**

- `Ctrl+Z` and `Ctrl+Y` cover everything done to the annotations since the book was opened, up to 200 steps. Writing a note is one step.
- After a deletion a line with `undo` stands above the footer for 10 seconds. The tombstone and the file deletion are queued at once, and may leave the device only after that time.
- Undoing later still works. The annotation comes back with a newer clock value than its deletion, which section 6.3 of the spec lets win.
- Notes have no save button. They are kept at every pause, and when the editor closes for any reason.

**Screen**

- **`link` and `ask` are missing beside a selection.** They come with Milestones 4 and 6. A word that does nothing looked broken in the first trial.
- **The header gains `notes`**, which opens the list at the right. It is closed at first, because only the page should be visible. Writing a note opens it. In a narrow window it takes the place of the contents.
- **On a phone** a pressed highlight opens the sheet of the approved screen. The list of all notes fills the screen, like the contents, instead of a bottom sheet.
- **Keys** for a selection or a pressed highlight: `1` to `4` for the colours, `H` for the one used last, `N` for a note, `Delete`, `Esc`. `Ctrl+M` opens the list.
- **A double click selects a word.** By touch a long press does, and the ends can then be moved.
- **Without the pen tool, a pen selects text like a mouse.**

**Colours**

- On the page a highlight is a little fainter than the table in DESIGN.md, because the approved screens show it so. The circles have the colours of the table.
- Light pages use `BlendMode.modulate`, as measured in [m0-pdf.md](m0-pdf.md).
- The dark theme uses a translucent colour instead of `screen`. It gives the same colour on dark paper and is cheaper to draw. `screen` would also be invisible on scanned pages, which stay light in the dark theme. Checked by eye on both.

**Date.** 2026-12-27
