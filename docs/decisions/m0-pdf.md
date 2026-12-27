# M0: large PDFs

**Status: decided for Windows, 2026-12-27: pdfrx, tuned as below.** The iPad and a real Android tablet are still to be measured.

## Decision

Use pdfrx with these settings, on every platform until the other devices are measured:

1. **Highlights:** draw each rectangle with `BlendMode.modulate` and an opaque light colour. Do not use `multiply`, or any other blend mode from `screen` onwards: they make Flutter's renderer copy the screen for every shape.
2. **Ink:** build the finished strokes of a page once into a single `Vertices` mesh, in fractions of page width, and draw it with one `drawVertices` call. Scale the canvas for zoom, keep the mesh, and dispose of it when the page is far away. Do not draw segment by segment.
3. **Viewer:** `maxImageBytesCachedOnMemory` 30 MB, `horizontalCacheExtent` and `verticalCacheExtent` 0.25. This saves memory and is optional: the M1 reader keeps pdfrx's own values, see [m1-reader.md](m1-reader.md). Reconsider it when M2 adds overlays, and on the iPad.
4. **Painting:** both go in `pagePaintCallbacks`. `TestOverlays` in `spikes/risk_checks/lib/test_overlays.dart` is a working example.

Not covered: `modulate` darkens, so it does not suit dark pages. For night mode try a plain translucent colour, which is equally cheap, and measure it.

## Evidence

Steps are in [spikes/risk_checks](../../spikes/risk_checks/README.md).

**Question.** Does pdfrx handle a 1,000-page and a large scanned PDF with overlays while zooming?

**Tried, 2026-12-27.** pdfrx 3.9.1 on Flutter 3.50.4 with two generated files: 1,000 pages of text (5 MB) and 300 scanned A4 pages at 300 dpi (250 MB). Every page carries 40 highlights and 30 pressure-width ink strokes. The app scrolls, zooms from 1x to 4x and jumps to 15 random pages by itself.

**First attempt on the Linux cloud machine**, release build, 1280x632, 4 cores, **no graphics card**:

| | Text, 1,000 pages | Scanned, 300 pages |
|---|---|---|
| Open to sharp first page | 214 ms | 183 ms |
| Jump to a random page until sharp, median / worst | 146 / 204 ms | 177 / 202 ms |
| Preparing a frame while scrolling, median / 99th percentile | 2.7 / 8.0 ms | 2.0 / 6.2 ms |
| Drawing a frame while scrolling, overlays on, median | 49 ms | 48 ms |
| Drawing a frame while scrolling, overlays off, median | 30 ms | 29 ms |
| Memory before opening / at peak | 290 / 887 MB | 875 / 1,091 MB |

The scanned file was opened second in the same run, so its starting memory includes what the first one left behind.

**First attempt on GitHub's machines**, debug builds, also without a graphics card, overlays on. These show that it runs and how memory behaves. The times are far slower than a release build on a real device.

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

**Owner's Windows PC, comparison, 2026-12-27.** Release build, 1920x1041, 60 Hz:

| | No overlays | **Tuned** | First attempt |
|---|---|---|---|
| Text: open to sharp first page | 61 ms | **78 ms** | 106 ms |
| Text: late frames scrolling | 0 of 632 | **0 of 630** | 138 of 203 |
| Text: late frames zooming | 0 of 394 | **0 of 392** | 66 of 75 |
| Text: jump, median / worst | 108 / 132 ms | **111 / 137 ms** | 594 / 941 ms |
| Text: memory before / at peak | 616 / 771 MB | **645 / 651 MB** | 1,216 / 1,934 MB |
| Scans: open to sharp first page | 468 ms | **1,534 ms** | 878 ms |
| Scans: late frames scrolling | 0 of 631 | **143 of 552** | 231 of 242 |
| Scans: late frames zooming | 0 of 387 | **0 of 410** | 83 of 92 |
| Scans: jump, median / worst | 320 / 788 ms | **199 / 243 ms** | 435 / 805 ms |
| Scans: memory before / at peak | 399 / 862 MB | **726 / 748 MB** | 1,349 / 2,018 MB |

Late means over 16.7 ms. Each setup starts with memory the one before it left behind. The owner's words: "Scroll and zoom feel smooth".

**GitHub's Windows machine**, debug build, no graphics card: tuning took drawing a frame of the text file while scrolling from 203 to 21 ms, and peak memory from 1,507 to 788 MB.

**What this shows**

- Tuned, 40 highlights and 30 strokes per page cost next to nothing on the text file. The slowness came from how the test drew them, not from pdfrx.
- Peak memory falls from about 2 GB to about 700 MB.
- **Unexplained: the tuned scanned file had 143 late frames while scrolling**, and opened in 1.5 s. Zooming the same pages had none, and on the cloud machine four runs with and without the overlays and the smaller cache drew scans equally fast (26 to 29 ms), so the settings are not an obvious cause. One suspect is the test, which wrote the 250 MB file again just before each setup and may have kept Windows busy. Against that, the run without overlays was also preceded by a write and had no late frame. The test now writes the file once and reports late frames per half. Whoever builds the PDF reader should measure a real scanned book on this PC before M1 is signed off.
