# Remaining release gates

| Gate | Status and evidence required |
| --- | --- |
| Physical Android performance | Pending. Resume UI-06-R3 on an authorized handset in profile mode, recording refresh, thermal state, cold entry and result mounting against the fixed-order baseline. UI-07 uses simulator runs for functional verification. [R3 protocol](../ui-06-r3/PHYSICAL-BENCHMARK-RESULTS.md) |
| Spoken accessibility | Pending. Prior Android TalkBack focus movement is documented separately. Verify speech output, focus order and announcements on authorized Android and iOS devices. [R1 native focus evidence](../ui-06-r1/REMAINING-DEVICE-QA.md) |
| Native and lifecycle QA on hardware | Pending. Verify real camera capture, denial/recovery, background privacy snapshots and offline behavior on a device. Simulator lifecycle and widget authorization tests provide separate evidence. |
| Independent security approval | Pending. Regressions preserve exact revisions, freshness, citation ownership, excerpt limits, download ledgers, installation identity and withdrawal. Independent security approval remains separate from the test suite. |
| Academic submission | Pending instructor and team action on the signed APK, physical demo, Figma View link, final report, team authorship and reviewed PR workflow. [Delivery checklist](ACADEMIC-DELIVERY-CHECKLIST.md) |
| Public release | Pending production Firebase, trusted HTTPS backend, publication and source permissions, release signing, and independent QA. NCTB remains inactive. The instructor sandbox uses self-authored content. |

The R2 debug simulator recorded a 12.11 ms median warm Practice UI p95 and 4.33 ms raster p95, 22.92 ms cold UI p95, 28.13 ms assessment entry and 30.48 ms submission-to-result. Those timings locate the physical profiling questions. UI-07 keeps the fixed-order method and makes no performance-closure claim. [R2 results](../ui-06-r2/CONTROLLED-BENCHMARK-RESULTS.md)
