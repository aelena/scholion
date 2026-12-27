# The website

**Question.** How is the companion website built and hosted?

**Choice.** One page of plain HTML and CSS in `site/`, published to GitHub Pages by `.github/workflows/website.yml`. It has no build step, no scripts, no analytics and nothing loaded from other servers, in keeping with the app.

- **Look.** The colours, faces and rules of docs/DESIGN.md, in both themes. A colour changed in `tokens.dart` has to be changed in `site/style.css` as well.
- **Pictures.** `test/site/site_pictures_test.dart` draws them with the app's own screens and sample books, straight into `site/pictures/`. They are golden images, so a change to a screen fails the tests until the site's pictures are redrawn: `flutter test --update-goldens test/site/site_pictures_test.dart`.
- **Fonts.** The app's font files, whole, compressed as WOFF2, with their licences beside them.
- **Words.** Only what works on `main`, and plainly that it is an early version.

**Going live.** Under Settings > Pages, choose `GitHub Actions` as the source, then run the `Website` workflow once from the Actions tab. After that, each change to `site/` on `main` is published. Until then the workflow publishes nothing. The address will be `https://aelena.github.io/scholion/`; with a domain of its own, change the addresses in the head of `site/index.html`.

**At a release.** Update the text under "An early version" and link to the release's files.

**Date.** 2026-12-27
