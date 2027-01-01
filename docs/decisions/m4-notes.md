# Milestone 4: linked notes

Points the spec and the design leave open. Each is easy to reverse. The fields of the synced files are unchanged. Milestone 4 was started before Milestone 3, because OneDrive sync waits for the app's registration with Microsoft.

**What is stored**

- **A link in `body_md` is `[[z_…|Title]]`.** The spec does not say how it is written. The id lets a link survive renaming, and lets two notes share a title. The title is what the note was called when the link was written, for other apps and for when the note is gone. `[[z_…|Title|other words]]` shows other words. While a note is edited, the user sees and types `[[Title]]`.
- **`links` follows the text.** A new mention adds a link with the relation `related`, and removing the last mention removes the link. A link without any mention is kept.
- **`[[A title nobody has]]`** stays as it is and is no link yet. Pressing it makes the note.
- **`edges` is made only from `sources` and `links`.** A relation this version does not know counts as `related` there, and is kept in the note.
- **Links to a deleted note stay** in the notes that have them and read as plain words. The other note can come back by undo or by sync.
- **`auto_created`** is set for a note made from a highlight in one step, and cleared by any change the user makes.

**Deleting**

- Deleting a highlight takes its citation out of every note in the same transaction, and undo puts it back where it stood. The changed notes wait for ten seconds before they may leave the device, like the deletion itself.
- If that leaves a note that was made from the highlight and never touched, the line that reports the deletion offers `delete its note too`. It does not interrupt with a question.
- A deleted note can be brought back for ten seconds.

**Screen**

- **`linked from`** is a second list for the notes that link here. The approved screen has one list, but how a note is related reads differently in the two directions.
- **A note is read without its markup** and written with it. Pressing the text starts writing at that place. Everything is kept as it is typed.
- **HTML in a note is shown as text, and pictures as their description**, so a note never fetches anything.
- **`link`** beside a selection or a highlight, or the key `L`, puts it into a note that is there or a new one. The notes that cite a highlight stand below it in the reader.
- **A note stands beside its book** on the left, as in the approved screen, in windows at least 1,000 wide. In narrower ones it fills the screen. It takes the place of the contents, and of the list of notes unless all three fit. Letters typed in it never act on the page.
- **The user's own words on a highlight** stand below its passage in every linked note that cites it, and in the export. They belong to the highlight and are written in the book, behind `note` or `edit`. Longer thoughts go in the linked note's own text. Notes inside notes were considered and left out, because two notes can already link to each other.
- **A highlight's note reads as Markdown** like a linked note, so web addresses in it can be pressed. `[[` stays as it is there: `link` does that.
- **`delete note`** deletes only what the user wrote. On a highlight it leaves the highlight, and `delete highlight` stands beside it. A linked note goes without the highlights it cites, from its own page or from the list. On a phone the list has no `delete`, because a scrolling thumb would find it. All of it can be undone for ten seconds.
- **`notepad`** on a highlight opens its page for longer thoughts, ready to write. It is a linked note that was made from the highlight, so there is no third kind of note and nothing new to store. Pressing it again opens the same one: the oldest note whose first source is this highlight. It stands beside the book, or fills the window over it.
- **Markdown shows as it will read while it is written.** The marks are seen only in the line with the caret. The text itself is never changed for this. The marks of lists and quotes always stay, because a letter can be hidden but not replaced. Words below the text and `Ctrl+B` and `Ctrl+I` set the marks, and Enter goes on with a list.
- **`link a note`** does the same as typing `[[`, because nobody finds `[[` alone. It stands below a note that is read and below the text while it is written. Selected words become what to look for.
- **A passage from another book** closes this book and opens the other one, with the same note beside it.
- **Search** finds notes by title first, then by text and tags, then by the words of the highlights they cite. A search in the library says how many notes it also found.
- **Tags** are edited behind the word `tags`. A theme in the coming graph of ideas is a note tagged `theme`.
- **Keys**: `Ctrl+N` for a new note, `Ctrl+F` to search, `Alt+Left` to go back, `Esc` to stop writing.

**Browsing**

- **The list of notes has four orders**: `latest`, `by theme`, `by book` and `in sequence`. Searching works in each, and the name of a theme or a book finds all of its notes.
- **`by theme` is an index.** Each theme shows two notes to start from and the rest when asked: first those the theme itself links to, then those with most links. So the user chooses the starting notes by linking to them from the theme. Notes without a theme stand last, so none is lost.
- **`by book`** has the notes that cite a book, in the order of its pages. An e-book has no pages of its own, so its notes follow the order of the words they cite.
- **A sequence is made of `extends` links.** A note that extends another stands behind it, the oldest first. This needs no new field in the synced files. The numbers, such as `1b2`, are worked out when they are shown and can change, so nothing refers to them. A note that extends several stands behind one of them only. Themes and projects gather others and are in no sequence. Projects are left out of `by theme` and `by book` too, because the library lists them.
- **Books open from the notes.** In `by book`, `open book` or the title opens a book where the user left it, and the page beside a note opens it at the passage. On a note, `open in book` stands beside each passage, because nothing showed that a quote can be pressed.
- **Long lists show a part at a time.** `latest` and the list beside a book have pages of 50. A theme starts with two notes, and a book or a sequence with five. `50 more` shows the rest step by step. The number of notes stands beside each. The app stays quick without this (5,000 notes open in under a second in a debug build), so it is for the eye only.
- **The list beside a book can be searched** once it has more than ten entries, by the words of a highlight, its note and the linked notes on it, with or without accents. It is not part of `find`, which looks in the book. Pressing a highlight in the book turns to its page of the list, even when the search does not find it.
- **`continue`** on a note asks for the next one, new or existing, and links it with `extends`. The note then shows the previous and the next one.

**Export and links**

- **Each note is one Markdown file** with YAML front matter: id, title, date, tags and the addresses of the passages it cites. Links between notes become ordinary relative links, which more apps follow than `[[`. A `[[title]]` that no note has yet stays as it is.
- **On Windows** the files go into a new folder inside the one the user chooses, so nothing is overwritten. **On Android and iPad** they come as one ZIP file, because an app cannot write to a folder of the user's there.
- **`scholion://open?book=…&ann=…`** closes what is open and shows the highlight. A link to a book that is not here says so. Anything but ids that look like ids is ignored, because links come from outside. Other programs may not know of a highlight, so `page` opens a PDF at a page, counted from 1 in the file, and `find` opens an e-book with a search for a few words, because its pages depend on the window. A highlight goes before both, and what does not fit is ignored: a page that is no number, or more than 200 letters to find.
- **`&file=…` in a link** says where the book is on this computer. When the library does not have the book and the file is there, one line offers `add and open`. Nothing is read or copied before the user presses it, and the file must be the very book that the link names, which its id proves. What goes wrong is said in the same line and stops nothing. If the user has opened something else meanwhile, the book is added and not opened. Only a whole path on this computer with the ending of a book is taken: a path to another computer would make Windows sign in there.
- **On Windows the app registers these links itself** at every start, for the current user only, because it has no installer. A link goes to the window that is open already.

**Date.** 2026-12-27
