# M0: pen input

**Status: decided for Windows, for now. Pending for the iPad,** which needs the Apple Pencil test. Steps are in [spikes/risk_checks](../../spikes/risk_checks/README.md).

**Question.** Do pressure and smooth strokes work on the owner's Windows pen and on the iPad with Apple Pencil?

**Tried, 2026-12-27.** A test page that draws with the pen, scrolls with a finger and records exactly what Flutter delivers: device kind, pressure, samples per second and the gap between samples. Its arithmetic is tested.

**Owner's Windows PC, 2026-12-27.** Windows 10 Home build 26300, release build, two runs of 12 and 11 strokes:

| What | Result |
|---|---|
| Recognised as | Pen, all strokes |
| Samples per second, median / best | 249 / 266 and 263 / 266 |
| Gap between samples, median / 99th percentile | 3.2 / 32.6 px and 4.1 / 17.5 px |
| Different pressures | 546, from 0.000 to 0.813, and 347, from 0.075 to 0.783 |
| Side button | Delivered |
| Tilt | Not delivered |
| How it felt | "It felt well" |

Not mentioned by the owner: whether a resting palm draws. No finger or palm touch was recorded in either run. A first run showed no strokes although ink had appeared. The log was emptied by **Clear** or by leaving the page, most likely. It now survives leaving the page.

**Read in the source of Flutter 3.50.4, not measured**

- Windows: pen support is in ([#165323](https://github.com/flutter/flutter/pull/165323), March 2026). It passes pressure from 0 to 1024, the eraser end and hover. It does not pass tilt.
- Windows: each window message gives one sample. Windows can merge several pen samples into one message, and Flutter does not ask for the merged ones (`GetPointerPenInfoHistory`).
- iPad: the same gap. Flutter forwards one sample per touch event and does not read `coalescedTouches`, where iPadOS puts the extra Apple Pencil samples.
- Android: the same gap again. The history inside a motion event is not read.

This raised the fear that fast curves would look angular. On the owner's Windows pen it did not come true: about 250 samples per second is four per screen refresh. The iPad may still differ.

**How to decide**

| Result on the device | Choice |
|---|---|
| Pressure varies, fast curves look round, ink keeps up | Use Flutter's own pointer events |
| Pressure works, but fast curves are angular or samples per second stay near the screen's refresh rate | Small native plugin that adds the missing samples, or smoothing if that looks good enough |
| Pressure is constant or the pen shows up as a mouse or finger | Small native plugin for pen input |

**Choice.** Windows: Flutter's own pointer events, no plugin. Accepted by the owner for now, and palm rejection is checked again in M2. iPad: open. Android is repeated once a tablet is bought, before M2 is signed off.
