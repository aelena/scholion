# M0: large PDFs

**Status: pending.** The first attempt was not smooth on the owner's Windows PC. A tuned version is ready to be measured there. The iPad comes later. Steps are in [spikes/risk_checks](../../spikes/risk_checks/README.md).

**Question.** Does pdfrx handle a 1,000-page and a large scanned PDF with overlays while zooming?

**Tried, 2026-12-27.** pdfrx 3.9.1 on Flutter 3.50.4 with two generated files: 1,000 pages of text (5 MB) and 300 scanned A4 pages at 300 dpi (250 MB). Every page carries 40 highlights and 30 pressure-width ink strokes. The app scrolls, zooms from 1x to 4x and jumps to 15 random pages by itself.

**Measured on the Linux cloud machine**, release build, 1280x632, 4 cores, **no graphics card**:

| | Text, 1,000 pages | Scanned, 300 pages |
|---|---|---|
| Open to sharp first page | 214 ms | 183 ms |
| Jump to a random page until sharp, median / worst | 146 / 204 ms | 177 / 202 ms |
| Preparing a frame while scrolling, median / 99th percentile | 2.7 / 8.0 ms | 2.0 / 6.2 ms |
| Drawing a frame while scrolling, overlays on, median | 49 ms | 48 ms |
| Drawing a frame while scrolling, overlays off, median | 30 ms | 29 ms |
| Memory before opening / at peak | 290 / 887 MB | 875 / 1,091 MB |

The scanned file was opened second in the same run, so its starting memory includes what the first one left behind.

**Measured on GitHub's machines**, debug builds, also without a graphics card, overlays on. These show that it runs and how memory behaves. The times are far slower than a release build on a real device.

| | Windows Server 2025 | iPadOS 26.4 simulator | Android 15 emulator |
|---|---|---|---|
| Text: open to sharp first page | 683 ms | 5,024 ms | Not measured |
| Text: jump, median / worst | 1.4 / 3.0 s | 0.9 / 2.4 s | **Failed**: a page took over 30 s |
| Text: memory before / at peak | 408 / 1,507 MB | 345 / 525 MB | Not measured |
| Scanned: open to sharp first page | 824 ms | 1,584 ms | 2,443 ms |
| Scanned: jump, median / worst | 1.7 / 2.8 s | 1.1 / 2.2 s | 16 / 22 s |
| Scanned: memory before / at peak | 973 / 1,656 MB | 336 / 484 MB | 643 / 1,092 MB |

On the Android emulator drawing one frame took over 2 seconds, so its times mean nothing for a tablet, and the failure is most likely the same cause. That is a guess until a real Android tablet is tried. The automatic Android run now covers the EPUB check only, which is what the milestone asks of the emulator.

**Owner's Windows PC, first attempt, 2026-12-27.** Release build, 1920x1041, 60 Hz, overlays on. **This fails the "no visible stutter" target.**

| | Text, 1,000 pages | Scanned, 300 pages |
|---|---|---|
| Scrolling: frames over 16.7 ms | 67 of 80 | 124 of 141 |
| Scrolling: drawing a frame, median / 99th percentile | 61 / 673 ms | 63 / 280 ms |
| Zooming: frames over 16.7 ms | 42 of 45 | 32 of 34 |
| Zooming: drawing a frame, median / 99th percentile | 71 / 783 ms | 98 / 818 ms |
| Jump to sharp page, median / worst | 892 / 2,231 ms | 836 / 1,154 ms |
| Memory before / at peak | 235 / 1,901 MB | 469 / 2,126 MB |

The opening times in that report, 1.5 and 21.5 s, are **not valid**. The clock ran until **Measure** was tapped, so they include the owner's own pause. This is fixed. The automatic runs were not affected.

**Tuning, on the Linux cloud machine**, text file, 1280x632, no graphics card, one change at a time:

| | Drawing a frame while scrolling, median | Memory at peak |
|---|---|---|
| First attempt | 47 ms | 1,014 MB |
| Highlights blended with `modulate` instead of `multiply` | 35 ms | 805 MB |
| Ink of a page as one mesh instead of 1,800 lines | 39 ms | 909 MB |
| Both | 29 ms | 766 MB |
| Both, image cache 30 MB instead of 100, a quarter of a screen drawn ahead instead of one | 31 ms | 686 MB |
| No overlays at all | 29 ms | 836 MB |

On scans, the last tuned row took memory from 1,026 to 808 MB and drawing from 47 to 30 ms.

**What this shows**

- Most of the avoidable cost was in how the test drew its overlays, not in pdfrx. `multiply` makes Flutter's renderer copy the screen for every highlight. `modulate` with an opaque colour gives the same look on white paper without the copy.
- Tuned, 40 highlights and 30 strokes per page cost almost nothing here. M2 should draw them this way.
- Memory falls by about a fifth to a third, which leaves it high. Single runs differ, as the last row shows.
- Whether Windows is now smooth is **not known**. pdfrx without overlays may itself be too slow there, and the new comparison shows that as well.

**How to decide, after the comparison on the owner's PC**

| Result | Choice |
|---|---|
| Tuned is smooth, or nearly as fast as no overlays and good to use | pdfrx with the tuned settings |
| Tuned is close to no overlays, but both stutter | The limit is pdfrx or the PC's graphics: try its rendering options, then alternatives |
| Tuned is still much slower than no overlays | Keep finished ink as a picture per page |

**Choice.** Open.
