# App icon

**Question.** What replaces Flutter's default icon?

**Tried.** Four marks in the app's own colours and typefaces, each at 16 to 256 px: an S over the ochre highlight, an S with a russet underline, lines of text with a mark in the margin, and the Greek abbreviation sigma chi under a bar.

**Choice.** The highlighted S, picked by the owner. The letter is Cormorant Garamond Medium, slightly thickened, converted to an outline so the icon needs no font.

- `docs/design/icon/app-icon.svg` is the master. `app-icon-small.svg` is a larger, heavier drawing used at 32 px and below, where the first one turns grey.
- **Android.** An adaptive icon from vector drawables, with a one-colour version for themed icons. PNGs cover Android 7, which has no adaptive icons.
- **Windows.** One `.ico` with nine sizes from 16 to 256 and rounded, transparent corners.
- **iPad.** Square and opaque, because the system rounds the corners itself.
- **One look.** The icon stays light in dark mode. A dark version was drawn and can be added later where the system supports it.

**If the icon changes.** Edit both SVGs, redraw every PNG and the `.ico` from them, and copy the shapes into `ic_launcher_foreground.xml` and `ic_launcher_monochrome.xml`.

**Date.** 2026-12-27
