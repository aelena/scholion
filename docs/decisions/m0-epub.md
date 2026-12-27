# M0: EPUB reader

**Status: pending.** Passes in two browser engines in the cloud. Windows, Android and iPad results follow below as they arrive.

**Question.** Does foliate-js work inside flutter_inappwebview on Windows, Android and iPad: selection, CFI, highlights, an AZW3 file, scripts blocked?

**Tried, 2026-12-27.** foliate-js 1.0.1 inside flutter_inappwebview 6.2.0-beta.3. The app serves the reader and the book from a private address on the device, with a Content Security Policy. Two test books: an EPUB whose second chapter makes 19 attempts to reach the network and 7 to run a script, and a plain AZW3 made with calibre. The page tests itself: it selects a sentence, takes its CFI, highlights it, enlarges the text to 180%, reopens the book, and each time checks that the highlight sits on the same words.

| Engine | Selection, CFI, highlights (EPUB and AZW3) | Scripts run / requests made |
|---|---|---|
| Chromium 159, in the cloud | Pass, highlight within 1 px | 0 / 0 |
| WebKitGTK 2.52, in the cloud | Pass, highlight within 1 px | 0 / 0 |
| Windows, WebView2 | PENDING_WINDOWS | |
| Android emulator | PENDING_ANDROID | |
| iPad simulator | PENDING_IPAD | |
| Owner's Windows PC and iPad, selecting by hand | Pending | Pending |

The two cloud rows are plain browsers, not flutter_inappwebview. With the policy switched off, the same book ran scripts and made 16 or 17 requests, so the traps do work. Both engines gave the same CFI for the same sentence, which sync depends on.

**Found on the way**

1. **The policy alone is not enough for comfort.** In Chromium a blocked page redirect (`<meta http-equiv="refresh">`) leaves the chapter blank. Removing scripts, frames and `meta http-equiv` before display fixes it for EPUB. This foliate-js version has no such hook for MOBI and AZW3, so M5 must add one.
2. **Pin foliate-js to the author's repository before M5.** The copy here is the npm package. It carries the author's name and MIT licence but was published by someone else. GitHub access from this session did not cover the author's repository, so the two were not compared.
3. Fixed-layout books need one more file, `construct-style-sheets-polyfill`, and were not tried.
4. **flutter_inappwebview 6.2.0-beta.3 is a beta.** The last stable version is 6.1.5 from October 2024.
5. **Its Windows part is ageing.** It uses C++ headers that Visual Studio 2026 rejects. One compiler switch in `windows/CMakeLists.txt` gets round it for now, but Microsoft says it will remove those headers soon.

**Choice.** Open until the owner has selected text by hand on both devices. So far foliate-js behind a private address with the policy above is the way to go.
