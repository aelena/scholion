# Projects

**Question.** How can the user group a few books that they work with towards something of their own?

**Choice**

- **A project is a page that holds books**, chosen by the owner on 2026-12-27 over a plain label on each book.
- **It is a zettel with the tag `project`**, as a theme is one with the tag `theme`. So it has a text, quotes, links, search, undo and Markdown export without anything new.
- **Its books are entries in `links`** whose `to` is a `book_id`: `{"to": "bk_…", "relation": "related"}`. This extends what `links` may hold. No field is added, and there is no migration. The merge rule for `links` (section 6.3 of the spec) already keeps books that two devices add while offline.
- **A book can be in several projects.** Taking it out, or deleting the project, never changes the book. Deleting a book everywhere takes it out of its projects in the same transaction.

**Screens**

- **`projects` is a group in the column of filters**, above the topics. It is there even before the first project, with the word `new`, because the owner looked for it there and found nothing. `new` asks for a name and then for the books.
- **A book is put into a project behind `more`**, because its details should stay quiet. A project's name can be typed there to make a new one. A new name that is still in the field when `done` is pressed counts too.
- **With a project chosen**, two words stand above the list: `open page` and `choose books`.
- **The page lists its books** with how much is marked in each. Pressing one opens it, with the page beside it where the window is wide enough.
- **`link` on a highlight** offers projects among the notes, and puts the quote on the page.

**Left out for now.** One list of all highlights in a project's books, an order of the books that the user can change, and projects inside projects.

**Rejected.** A list of projects in each book's `meta.json`. It gives no place to write, and renaming a project would rewrite every book in it.

**Date.** 2026-12-27
