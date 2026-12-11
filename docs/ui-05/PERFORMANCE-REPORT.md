# UI-05 performance

UI-02, UI-03 and UI-04 timed different debug journeys. UI-02 reported 4.73 ms UI p95. UI-03 reported 34.94 ms initially and traced UI-thread build and layout spikes in Learn entry, open chapter and reader actions. Final unrecorded UI-04 reported 37.67 ms UI p95. These numbers cannot establish a comparative speed improvement.

The real iPhone 17 / iOS 26.5 debug run captured 111 reported frames across Practice discovery, question selection and movement, review, submission, evidence and the recorded activity dashboard. Video recording was active. The settled two-second window contained zero frames.

| Metric | Observed |
| --- | ---: |
| Flutter UI mean / p95 | 7.57 / 35.33 ms |
| Raster mean / p95 | 4.41 / 8.20 ms |
| Frames over 16.67 ms in either phase | 17 of 111 |
| Settled idle frames | 0 |

The result and topic graphics use built-in determinate Flutter indicators. The result ring settles after a single short motion, or renders immediately with reduced motion. Reading and chart surfaces avoid backdrop-filter passes. The existing backdrop owns its repaint boundary. Evidence expansion reuses the existing disclosure widget. Only the active assessment question builds its answer options, and its count and review reflect controller state. Results and history still compose bounded report windows, with up to 20 questions per set, 50 history attempts and 20 recent reading events. No additional image or chart dependency is loaded.

The long-question test completed navigation across 20 mixed-script questions at 200%. It is a functional stress check. The measured native workload used a six-question assessment, and the run did not isolate per-stage layout, long-list jank, image decode or physical-device memory. The UI p95 exceeded the 60 Hz reference. Physical profile-mode runs and the unresolved UI-03 and UI-04 hot paths remain for the dedicated performance phase.
