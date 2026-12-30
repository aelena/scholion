# The website

**Question.** How is the companion website built and hosted?

**Choice.** One page of plain HTML and CSS in `site/`, published to GitHub Pages by `.github/workflows/website.yml`. It has no build step, no scripts, no analytics and nothing loaded from other servers, in keeping with the app.

- **Look.** The colours, faces and rules of docs/DESIGN.md, in both themes. A colour changed in `tokens.dart` has to be changed in `site/style.css` as well.
- **Pictures.** `test/site/site_pictures_test.dart` draws them with the app's own screens and sample books, straight into `site/pictures/`. They are golden images, so a change to a screen fails the tests until the site's pictures are redrawn: `flutter test --update-goldens test/site/site_pictures_test.dart`.
- **Social card.** `site/social-card.png` is what a shared link shows. It is a screenshot of `docs/design/source/SocialCard.html` at 1280 × 640 in the dark theme. GitHub takes the same file for the repository, by hand, under Settings > General > Social preview.
- **Fonts.** The app's font files, whole, compressed as WOFF2, with their licences beside them.
- **Words.** Only what works on `main`, and plainly that it is an early version.

**Going live.** Under Settings > Pages, choose `GitHub Actions` as the source, then run the `Website` workflow once from the Actions tab. After that, each change to `site/` on `main` is published. Until then the workflow publishes nothing. The address is `https://aelena.com/scholion/`: GitHub forwards `aelena.github.io` to the owner's own domain. If it changes, change the addresses in the head of the main and privacy pages in both languages, and the signup service, which accepts the form only from this address.

**Email me when it's ready.** The form at the top of the page is a plain HTML form, so the page still needs no scripts. It sends the address to a small service of the owner's, which keeps it with the name of the website and the time, and sends no messages. `site/privacy.html` says so, and has to change if the service does. To stop taking addresses, give the form the attribute `hidden`. The service accepts only a form sent from the site's own address, so the page must not have a `no-referrer` policy, a local copy cannot be used to test it, and a new domain has to be set there too. The workflow refuses to publish a form that is shown without an address. `site/signup/` has the pages that people are sent to afterwards, for a signup that worked and for one that did not.

**Languages.** English in `site/`, Spanish in `site/es/`, with the same pages under the same names and a toggle of two links on each. The site opens in English for everyone, because it has no scripts to look at the browser's language. `test/site/site_languages_test.dart` fails when a part, a link or a picture is in one language and not in the other; it cannot see that words have changed. The Spanish form also sends `lang=es`, which only decides the language of the page shown afterwards.

**Checks.** A pull request that changes only the website, the README, the decisions or the design files skips the Windows, Android and iPad builds: `scripts/app-changed.sh` holds the list. On `main` they always run, because a release needs them.

**Contact.** Every contact link is a `mailto:` whose subject starts with `[Scholion]`, so that the owner can filter the messages.

**At a release.** Under "An early version", in both languages, change the version in the links to the ZIP, its `.sha256` file and the release notes. Merge that only once the release is published, because the links of a draft fail for everyone. GitHub's `releases/latest` address leaves out pre-releases, so it does not work for an alpha.

**Date.** 2026-12-27
