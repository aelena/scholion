# Graph of ideas

**Status: approved by the owner, 2026-12-27.** Built in Milestone 4b. The synced file format is unchanged.

**Question.** How can quotes from different books be linked by theme and explored as a network, where a quote at the edge of one theme leads to another?

**Choice**

- **The graph is a second view of the notes**, beside the list. The list holds the same content, for keyboard and screen reader use and for themes too large to draw.
- **A theme is a zettel with the tag `theme`.** Its body says what the user thinks about it, its `sources` are the quotes, and its `links` go to other notes.
- **Every line comes from `edges`.** A quote cited by two themes joins them. No new synced data.
- **Positions are computed on the device**, the same each time, and not stored. A theme draws its 12 best-connected quotes and leaves the rest to the list.
- **Deleting a theme keeps its quotes.** Deleting a quote removes its citation, as section 5 of the spec already says.

**Named links between notes**

- **A line between two notes shows its relation and an arrow**, as in a concept map: *Attention is a choice* contradicts *habit*. Themes are notes, so they link the same way.
- **The words are the five relations of the spec**, labelled as in the notes screen: related, supports, contradicts, extends, example of. The `links` of a zettel and `edges` already hold them. Nothing new is stored.
- **Pressing the word** opens the link: change the relation, turn to either note, or remove it. `link a note` in the panel adds one, which needs no `[[` mention in the text.
- **On a phone** the words show only for the selected note or theme. The list shows every relation as text.
- **Lines to quotes carry no word**, because they all mean `cites`.
- **Left out, because they would change the synced format:** the user's own words, such as "depends on", and named links from one quote to another.

**How a quote gets a theme**

- The user picks or creates one with `link` on a highlight.
- The app suggests quotes that share uncommon words with a theme. This works offline. A suggestion is a dashed line until the user keeps it. Dismissed ones are remembered in a local table that is not synced.
- `ask` uses the user's own AI key, only on a press, after showing what will be sent. It comes with Milestone 6.

**Tried.** A simple shared-word match on 19 quotes from nine books, hiding each quote's themes in turn. The first guess was right for 7, wrong or tied for 4, and missing for 8. It is a weak helper. A small offline language model may do better, but its size and support on all three platforms are untested.

**Needed from sync (Milestone 3).** `sources`, `links` and `tags` of a zettel must merge item by item against the last synced version. With the rule in section 6.3, two devices that each add a quote to one note while offline would lose one of them. Ordinary notes have the same problem.

**Rejected.** A list of themes on each annotation. It changes the synced format, and renaming a theme would rewrite every annotation in it.

**Screens.** `docs/design/graph-all-themes.png`, `graph-one-theme.png` and `graph-phone.png`. The notes and AI suggestions in them are sample data.

## As built

Points the design left open. Each is easy to reverse.

- **Words in the header.** The list of notes has `graph`. In the graph, `list` and `graph` switch between the two forms, `notes` goes back, and `new theme` stands where `new note` was, because an unlinked note would not show there.
- **Which notes are drawn.** Those linked with a theme or citing one of its quotes, up to four for each theme. The list has all of them.
- **More than 12 themes.** Each draws its 5 best-connected quotes, and joining quotes are dots without words. Written out they would be too small to read, and their lines would cover the names. One open theme always draws 12.
- **The places** come from the ids. Themes stand on a loose grid, those that share most next to each other. Adding a theme or a quote can move others.
- **Removing a link** that the text mentions keeps the words there as plain words. Removing a link or a quote can be undone for ten seconds.
- **A new theme from a highlight** does not open its note, so reading goes on. It stays when the highlight is deleted.
- **Suggestions** look for words of four letters or more that at most 30 highlights have. Words such as "which" are left out for English only. In other languages they are ignored once they are common in the library.
- **`dismissed_suggestions`** is a new table on this device only.
- **`ask`** is not shown before Milestone 6.
