# M0: pen input

**Status: pending.** Needs the owner's Windows pen and the iPad with Apple Pencil. Steps are in [spikes/risk_checks](../../spikes/risk_checks/README.md).

**Question.** Do pressure and smooth strokes work on the owner's Windows pen and on the iPad with Apple Pencil?

**Tried, 2026-12-27.** A test page that draws with the pen, scrolls with a finger and records exactly what Flutter delivers: device kind, pressure, samples per second and the gap between samples. Its arithmetic is tested.

**Owner's Windows PC, 2026-12-27: inconclusive.** Windows 10 Home build 26300, release build. Flutter recognised the pen, with 54 hover events, but recorded no touch of any kind on the page. Either nothing was written before the result was copied, or pen contact is not getting through. It has to be repeated.

**Read in the source of Flutter 3.50.4, not measured**

- Windows: pen support is in ([#165323](https://github.com/flutter/flutter/pull/165323), March 2026). It passes pressure from 0 to 1024, the eraser end and hover. It does not pass tilt.
- Windows: each window message gives one sample. Windows can merge several pen samples into one message, and Flutter does not ask for the merged ones (`GetPointerPenInfoHistory`).
- iPad: the same gap. Flutter forwards one sample per touch event and does not read `coalescedTouches`, where iPadOS puts the extra Apple Pencil samples.
- Android: the same gap again. The history inside a motion event is not read.

So pressure will probably work, and the real risk is **smoothness**: fast curves may look angular because samples are missing.

**How to decide**

| Result on the device | Choice |
|---|---|
| Pressure varies, fast curves look round, ink keeps up | Use Flutter's own pointer events |
| Pressure works, but fast curves are angular or samples per second stay near the screen's refresh rate | Small native plugin that adds the missing samples, or smoothing if that looks good enough |
| Pressure is constant or the pen shows up as a mouse or finger | Small native plugin for pen input |

**Choice.** Open until both devices are tested. Android is repeated once a tablet is bought, before M2 is signed off.
