# Risk checks

A throwaway app for the four Milestone 0 questions. Nothing here is meant for the real app, and it can be deleted once the notes in `docs/decisions/` are decided. It ignores `docs/DESIGN.md` on purpose.

| Check | Code | Decision note |
|---|---|---|
| Pen | `lib/pen_check.dart`, `lib/pen_log.dart` | [m0-pen.md](../../docs/decisions/m0-pen.md) |
| Large PDFs | `lib/pdf_check.dart`, `lib/test_pdf.dart` | [m0-pdf.md](../../docs/decisions/m0-pdf.md) |
| EPUB | `lib/epub_check.dart`, `lib/epub_server.dart`, `assets/reader/` | [m0-epub.md](../../docs/decisions/m0-epub.md) |
| OneDrive | `lib/onedrive_check.dart`, `lib/graph_check.dart` | [m0-onedrive.md](../../docs/decisions/m0-onedrive.md) |

## Steps for the owner

Every check ends in a **Result** window with a **Copy** button. Paste each result into the reply, with the device model.

### Install (10 minutes)

1. Open the newest green "Risk checks" run under the repository's **Actions** tab and download `risk-checks-windows` and `risk-checks-ipad` at the bottom of the page.
2. **Windows:** unzip, then start `risk_checks.exe`. If Windows warns about an unknown publisher, choose *More info*, then *Run anyway*.
3. **iPad:** unzip to get `risk-checks.ipa` and install it from the PC with Sideloadly or AltStore, as described in [RUNNING.md](../../docs/RUNNING.md). A free Apple ID works for 7 days.

### 1. Pen, on both devices (5 minutes)

1. Open **1. Pen** and write three lines at normal speed, then one fast signature, then some strokes from very light to very hard.
2. Rest your palm on the screen while writing. Then scroll with one finger. Neither should draw.
3. Tap **Show result** and copy it. **Start over** empties the log.
4. Also say in your own words: does the ink keep up with the nib, are fast curves round or angular, and did the palm draw or move the page?

### 2. Large PDFs, on both devices (10 minutes)

1. Open **2. Large PDFs**, tap **Compare on text** and leave the device alone for about 2 minutes. It opens the 1,000-page file three times: without overlays, with the tuned settings and with the first attempt. Copy the result.
2. Do the same with **Compare on scans**. Writing that 250 MB file takes a few seconds.
3. If you have a big scanned book of your own, open it with **My own PDF** and tap **Measure the open document**.
4. Scroll and pinch by hand in any of them. The tuned settings are in use then. Say whether you saw stutter, white pages or a crash.

### 3. EPUB, on both devices (5 minutes)

1. Open **3. EPUB**. Select a few words by touch, mouse and pen, and tap **Highlight**.
2. Tap **Larger** and **Smaller** a few times. The highlight should stay on the same words.
3. Tap **AZW3** and repeat.
4. Tap **Run the check** at the top right, wait about 15 seconds and copy the result.

### 4. OneDrive, on one device (20 minutes)

Register the app once. Microsoft no longer lets a plain personal account do this: it needs a directory. A work or school account that may register apps is enough. Otherwise sign up for a free Azure account, which may ask for a card to confirm who you are. Registering an app costs nothing.

1. Sign in at <https://entra.microsoft.com> and open **Entra ID > App registrations > New registration**.
2. Name: `Scholion test`. Supported account types: the option that includes **personal Microsoft accounts**. Leave the redirect address empty. Select **Register**.
3. Copy the **Application (client) ID** from the overview. It is not a secret. Do not create a client secret.
4. Under **Authentication**, set **Allow public client flows** to **Yes** and save.

Then run the check, signing in with the **personal** account whose OneDrive you will use. It makes a small app folder, uploads 100 MB, reads it back and deletes both test files.

5. Open **4. OneDrive**, paste the client ID, keep **App folder only** and tap **Run**. Enter the code it shows on the Microsoft page.
6. Copy the result, also if it says STOPPED.
7. Only if the first run stopped at "app folder" with HTTP 403: choose **All files (fallback)** and run, then switch back to **App folder only** and run a third time. Copy all three results. The [note](../../docs/decisions/m0-onedrive.md) explains why.
8. To undo everything, remove the app at <https://account.live.com/consent/Manage> and delete its folder under **Apps** in OneDrive.

## For developers

- `flutter test test` checks the test code. `flutter test integration_test -d <device>` runs the EPUB and PDF checks on a real engine.
- `dart run tool/serve_epub.dart` prints an address that runs the EPUB check in any browser, then prints the report.
- `python3 tool/make_fixtures.py` makes the scans and the AZW3 file again.
- Building for Linux needs WPE WebKit, which Ubuntu 24.04 does not package.
