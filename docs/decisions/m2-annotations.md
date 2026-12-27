# Milestone 2: highlights, notes, pen ink, export and deleting books

Points the spec and the design leave open. Each is easy to reverse. The synced file format is unchanged.

**What is stored**

- **One highlight for each page.** An anchor has one `page_index`, so a selection over two pages makes two highlights. They are made, and undone, in one step.
- **`rects` has one entry for each line**, as high as the letters on it. The app draws it a tenth of a line height larger.
- **`char_start` and `char_end` count in the text as pdfrx delivers it.** Another version may count differently, so drawing uses `rects`. The file of a book never changes, and neither do they.
- **`text` and `quote` are made readable**: no line breaks, and words split between two lines are put together. Words that really have a hyphen there lose it.
- **A note is always on a highlight.** Pressing `note` highlights first, in the colour used last. The kind `note` is read, shown in the list and never written yet.
- **Citations** in linked notes are removed when a highlight is deleted, and come back when that is undone: see [m4-notes.md](m4-notes.md).

**Undo**

- `Ctrl+Z` and `Ctrl+Y` cover everything done to the annotations since the book was opened, up to 200 steps. Writing a note is one step.
- After a deletion a line with `undo` stands above the footer for 10 seconds. The tombstone and the file deletion are queued at once, and may leave the device only after that time.
- Undoing later still works. The annotation comes back with a newer clock value than its deletion, which section 6.3 of the spec lets win.
- Notes have no save button. They are kept at every pause, and when the editor closes for any reason.

**Screen**

- **`ask` is missing beside a selection.** It comes with Milestone 6. A word that does nothing looked broken in the first trial.
- **The header gains `notes`**, which opens the list at the right. It is closed at first, because only the page should be visible. Writing a note opens it. In a narrow window it takes the place of the contents.
- **On a phone** a pressed highlight opens the sheet of the approved screen. The list of all notes fills the screen, like the contents, instead of a bottom sheet.
- **Keys** for a selection or a pressed highlight: `1` to `4` for the colours, `H` for the one used last, `N` for a note, `Delete`, `Esc`. `Ctrl+M` opens the list.
- **A double click selects a word.** By touch a long press does, and the ends can then be moved.
- **Without the pen tool, a pen selects text like a mouse.**

**Colours**

- On the page a highlight is a little fainter than the table in DESIGN.md, because the approved screens show it so. The circles have the colours of the table.
- Light pages use `BlendMode.modulate`, as measured in [m0-pdf.md](m0-pdf.md).
- The dark theme uses a translucent colour instead of `screen`. It gives the same colour on dark paper and is cheaper to draw. `screen` would also be invisible on scanned pages, which stay light in the dark theme. Checked by eye on both.

**Pen ink**

- **Every stroke is kept when the pen is lifted**, in one transaction, so a crash of the app loses at most the stroke being drawn. A power cut can lose the last few, as decided in [m1-library.md](m1-library.md): waiting for the disk after each stroke could make the pen stutter. A stroke is also one step of undo.
- **Strokes on one page with pauses under 2 seconds are one annotation**, up to 4000 points. A word or a sketch is then one entry in the list, and one small file to sync.
- **The strokes lie in their own table** (`docs/schema/003_ink.sql`), as the compressed file that sync uploads. Lists of annotations stay small.
- **The anchor of ink has `rects` with one box around it**, and no `char_start`, `text` or `quote`. The spec does not say what it holds.
- **`width` is 0.003 of the page width** unless another is chosen, and pressure makes a line from about a third of that to two and a half times as wide. This follows the pen trial.
- **The word `pen`** in the header, or `Ctrl+P`, takes the pen out. `Esc` puts it away.
- **Five pen colours and a slider for the width** stand in the footer while the pen is out: `ink`, `slate`, `sage`, `ochre` and `rose`, each lighter in the dark theme. The file already had a colour and a width for each stroke, so its form is unchanged. A colour that this version does not know is drawn as `ink` and keeps its name.
- **The width goes from 0.001 to 0.012 of the page width.** Each step on the slider multiplies it, because thin pens differ most. The arrow keys work too.
- **The pen stays as it was left**, in `local_state`, so on this device only.
- **Pressed ink can take another colour**, all of its strokes in one step of undo. Its width stays.
- On a phone, the pen's two rows take the place of the page number. A window below 1,080 dp has no words for the zoom beside it.
- **While the pen is out**, the pen and the left mouse button draw and a finger scrolls. A touch while the pen writes, or within half a second after it was seen, counts as the palm and does nothing.
- **`erase`** beside the pen's colours, or the key `E`, turns the pen or the mouse into an eraser of whole strokes. So does the other end of the pen, where it has one. Choosing a colour or putting the pen away ends it. With the pen put away, pressed ink can be deleted as a whole.
- Ink of a newer version, or damaged ink, is kept and not drawn.
- On scanned pages, which stay light in the dark theme, the lighter ink is pale.

**Export**

- **Highlights, notes and ink become ordinary PDF annotations in a copy**, written by the PDFium that the app already contains. Other programs can then show the notes and remove a highlight. Changing the page itself would have made that impossible.
- **The copy has the light colours** in either theme, because the pages are light.
- **A protected book stays protected.** Its password is asked again, because the app does not keep it.
- **What cannot be placed is counted** and the user is told, such as ink from a newer version.
- **Markdown** has a heading for each page, highlights as quotes and notes as they were written. Ink is only mentioned.
- Checked by eye in Poppler, which shares no code with PDFium, on pages turned to all four sides and cropped. The hash of the source file is compared in a test.

**Deleting books**

- **`more` returns to a book's details**, with both exports and both ways to delete.
- **Deleting everywhere leaves one tombstone for the book and one for each annotation.** With only the first, adding the same file again would bring back annotations that another device still has.
- **There is no undo**, as in the spec. The confirmation says how many annotations are deleted.
- **A file removed from this device before it was uploaded cannot come back from sync.** The confirmation says so, and the book then offers `import again`. Its upload keeps waiting in `sync_outbox`. Milestone 3 must skip an upload whose file is missing, not drop it.
- The file is moved aside first, then the database changes, then the file is deleted. If the database refuses, the file goes back.

**Date.** 2026-12-27
