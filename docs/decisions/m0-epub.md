# M0: EPUB reader

**Status: decided for Windows, 2026-12-27: foliate-js in flutter_inappwebview, set up as below.** The self-test also passes on an Android emulator and an iPad simulator. The owner's iPad and a real Android tablet are still to be tried.

## Decision

Use foliate-js inside flutter_inappwebview, with these rules:

1. **Private address.** The app serves the reader page and the book from `127.0.0.1`, on a random port and under a random path, and answers nothing else. Android needs `network_security_config.xml` for this address, and iOS needs `NSAllowsLocalNetworking`.
2. **Content Security Policy** on every response, as in `readerPolicy` in `spikes/risk_checks/lib/epub_server.dart`. It allows the app's own scripts and the book's own images, styles and fonts, and nothing else.
3. **Clean each chapter before showing it:** remove `script`, `iframe`, `object`, `embed` and `meta[http-equiv]`, as `disarm` does in `assets/reader/reader.js`. Without this a blocked page redirect leaves a blank chapter. The policy stays the real protection.
4. **Highlights** are stored as CFI plus quote, and drawn by foliate-js itself.
5. **Links** never open inside the reader.
6. **Keep the hostile test book** as an automatic test, including the run without the policy that proves the traps work.

To do in M5:

- Take foliate-js from its author's repository at a pinned commit, not from the npm copy used here, and run this check again.
- Add the cleaning of rule 3 for MOBI and AZW3, which this version offers no hook for.
- Add `construct-style-sheets-polyfill` for fixed-layout books and try one.
- Keep the compiler switch in `spikes/risk_checks/windows/CMakeLists.txt`, or the Windows build fails with Visual Studio 2026.

## Evidence

Steps are in [spikes/risk_checks](../../spikes/risk_checks/README.md).

**Question.** Does foliate-js work inside flutter_inappwebview on Windows, Android and iPad: selection, CFI, highlights, an AZW3 file, scripts blocked?

**Tried, 2026-12-27.** foliate-js 1.0.1 inside flutter_inappwebview 6.2.0-beta.3. The app serves the reader and the book from a private address on the device, with a Content Security Policy. Two test books: an EPUB whose second chapter makes 19 attempts to reach the network and 7 to run a script, and a plain AZW3 made with calibre. The page tests itself: it selects a sentence, takes its CFI, highlights it, enlarges the text to 180%, reopens the book, and each time checks that the highlight sits on the same words.

| Engine | Selection, CFI, highlights (EPUB and AZW3) | Scripts run / requests made |
|---|---|---|
| Chromium 159, in the cloud | Pass, highlight within 1 px | 0 / 0 |
| WebKitGTK 2.52, in the cloud | Pass, highlight within 1 px | 0 / 0 |
| Windows Server 2025, WebView2 158 | Pass, highlight within 1 px | 0 / 0 |
| Android 15 emulator, WebView 124 | Pass, highlight within 1 px | 0 / 0 |
| iPadOS 26.4 simulator, WKWebView | Pass, highlight within 1 px | 0 / 0 |
| **Owner's Windows PC**, Windows 10 Home build 26300, WebView2 159 | Pass twice, highlight within 1 px | 0 / 0 |
| Owner's iPad | Pending | Pending |
| Highlighting by hand on the owner's Windows PC | Pass: "highlight remains stable" | |
| Highlighting by hand on the iPad | Pending | |

The two cloud rows are plain browsers. The two simulators and the two Windows machines ran the real app with flutter_inappwebview. With the policy switched off, the same book ran scripts and made 14 to 17 requests on every engine, so the traps do work. All six gave the same CFI for the same sentence, which sync depends on.

**Found on the way**

1. **The policy alone is not enough for comfort.** In Chromium, and so on Windows and Android, a blocked page redirect (`<meta http-equiv="refresh">`) leaves the chapter blank. Removing scripts, frames and `meta http-equiv` before display fixes it for EPUB. This foliate-js version has no such hook for MOBI and AZW3, so M5 must add one.
2. **Pin foliate-js to the author's repository before M5.** The copy here is the npm package. It carries the author's name and MIT licence but was published by someone else. GitHub access from this session did not cover the author's repository, so the two were not compared.
3. Fixed-layout books need one more file, `construct-style-sheets-polyfill`, and were not tried.
4. **flutter_inappwebview 6.2.0-beta.3 is a beta.** The last stable version is 6.1.5 from October 2024.
5. **Its Windows part is ageing.** It uses C++ headers that Visual Studio 2026 rejects. One compiler switch in `windows/CMakeLists.txt` gets round it for now, but Microsoft says it will remove those headers soon.
