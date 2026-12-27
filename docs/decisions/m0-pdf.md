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

**What this shows**

- Opening and jumping are well inside the 1 second target, even here.
- Drawing times say nothing about real devices, because the processor did the graphics work. They do show that overlays drawn stroke by stroke add about 60%. Ink should be cached as a picture per page in M2.
- Memory is the thing to watch. pdfrx limits its image cache to 100 MB by default, yet the app grew by about 600 MB. Part of that is software graphics, which a real device keeps elsewhere. iPadOS closes apps that use too much.

**How to decide**

| Result on the device | Choice |
|---|---|
| No visible stutter, no crash, few frames over 16.7 ms | pdfrx as it is |
| Stutter or high memory | Tune the cache size and how far ahead pages are drawn, cache ink, then measure again |
| Still poor after tuning | Consider alternatives |

**Choice.** Open. pdfrx looks right so far and nothing seen here argues against it.
