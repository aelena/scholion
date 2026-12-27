# Library screen in Milestone 0

Points the spec, the design text and the approved screens leave open or disagree on. Each is easy to reverse.

- **Touch targets.** The screens draw 36 and 44 px words; SPEC section 8 asks for 48 dp. Windows uses the drawn sizes, Android and iPad use 48.
- **Between phone and wide.** The approved screens cover 1,360 and 390 wide. From 700 to 1,000, such as an upright tablet, list and details stand side by side and the filters open from the word `filter`. Text at 200% switches to a simpler layout sooner.
- **Closing the filter sheet.** The sheet of words ends with `close`, because an iPad has no back button.
- **Words that do nothing yet.** `import`, `read`, `continue`, `download`, `edit`, `more`, `notes`, and `search` on the phone are drawn but announced as unavailable. They arrive with the milestone that builds them.
- **Search.** On wide screens it matches titles and authors of the sample books. Milestone 1 replaces it with the search index.
- **Theme.** Follows the system. The manual override needs a place in the design first.
- **Data.** Sample books from the approved screens, held in memory. The database starts in Milestone 1 with `docs/schema/001_init.sql` as its first migration.
- **App icon.** Still Flutter's default. The design has none yet.

**Date.** 2026-12-27
