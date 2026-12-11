# UI-03 performance report

The library and reader use no content backdrop filters. The library's static Aurora backdrop and procedural jacket are isolated from layout paints. The section body and the chapter navigation use native scrollables. PDF previews retain the existing width buckets and decode caps. Zoom requests the visible region on settle and discards the canvas while authorization is unresolved. No new fonts, runtime dependency, bitmap covers or 3D rendering were introduced.

The final iPhone 17 simulator journey exercises Library → chapter → contents → warm paper → original PDF → zoom. It produced 176 samples with native PDFKit in a debug build:

| Stage | Mean | p95 |
|---|---:|---:|
| Flutter UI build | 5.64 ms | 34.94 ms |
| Raster | 1.45 ms | 3.73 ms |

16 frames exceeded 16.67 ms in either stage. The following two-second idle window reported zero frames. These samples include route changes, a fling, and PDF work. They do not isolate the cause of the UI-thread spikes, and are not comparable with UI-02's home-only journey. No memory benchmark or physical-device result is claimed. Profile long books, reflow and zoom on a mid-range Android phone before setting a commercial performance bar.
