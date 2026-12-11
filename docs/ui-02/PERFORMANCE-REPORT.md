# UI-02 performance

Home has two deliberate backdrop-filter regions (reading hero and Teacher entry) in the standard appearance and none in lightweight. The navigator uses tinted elevation without a filter. The procedural backdrop is static and isolated by a repaint boundary. No additional images, font families or dependencies were introduced.

The Home orb settles after one 3.6-second cycle. The tested production navigation still uses the indexed-stack route containers. Protected content has no exit animation that could add an extra exposure interval. There is no synthetic benchmark comparison against UI-01 because those captures ran different code.

The included simulator integration records frame samples during actual four-tab navigation and a Home fling, followed by a settled interval. In the two iPhone 17 simulator debug runs:

| Run | Samples | UI p95 | Raster p95 | Frames above 16.67 ms in either stage | Reported frames over 2 s settled |
|---|---:|---:|---:|---:|---:|
| 1 | 177 | 4.67 ms | 6.70 ms | 6 | 0 |
| 2 | 174 | 4.73 ms | 6.09 ms | 5 | 0 |

These are not hardware benchmarks or an isolated measurement of blur overhead. The Android debug build and the lightweight renders do not establish a frame-time comparison.

Next measurement: on a mid-range Android phone, measure a cold launch, both navigation directions, long Home scrolling, idle, and dark/light plus lightweight at the same viewport. Record at least 100 active frames after startup, compare UI and raster p95 separately against the 16.7 ms budget at 60 Hz, and check idle callbacks after settling. Also measure accessibility settings and high-refresh hardware before making a product performance claim.
