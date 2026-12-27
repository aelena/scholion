# M0: large PDFs

**Status: pending.** Works in the cloud. Smoothness and memory need the owner's Windows PC and iPad. Steps are in [spikes/risk_checks](../../spikes/risk_checks/README.md).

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

**Owner's Windows PC, 2026-12-27.** The owner reports that all documents seemed to load well. The measurement has not been run there yet.

**What this shows**

- Opening and jumping are well inside the 1 second target, even here.
- Drawing times say nothing about real devices, because the processor did the graphics work. They do show that overlays drawn stroke by stroke add about 60%. Ink should be cached as a picture per page in M2.
- Memory is the thing to watch. pdfrx limits its image cache to 100 MB by default, yet the app grew by about 600 MB on Linux and 1,100 MB on Windows. Part of that is software graphics, which a real device keeps elsewhere. iPadOS closes apps that use too much.

**How to decide**

| Result on the device | Choice |
|---|---|
| No visible stutter, no crash, few frames over 16.7 ms | pdfrx as it is |
| Stutter or high memory | Tune the cache size and how far ahead pages are drawn, cache ink, then measure again |
| Still poor after tuning | Consider alternatives |

**Choice.** Open. pdfrx looks right so far. Memory on Windows and speed on a real Android tablet are the open worries.
