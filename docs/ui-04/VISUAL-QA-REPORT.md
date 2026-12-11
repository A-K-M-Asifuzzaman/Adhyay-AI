# Visual QA

## Production captures

The iPhone 17 simulator captures are from the actual app running its bundled demonstration content. The [native recording](motion/ios-teacher-journey.mp4) shows the Teacher entry, selecting a chapter, typing and submitting, real progress, expanding evidence, opening its original page and entering Photo Question. The silent clip was trimmed and resized for review. The native integration test asserts the chapter change, answer and source-page identity.

| State | Evidence |
| --- | --- |
| Previous production Teacher | [UI-03 golden from the base commit](screenshots/baseline/teacher-ui03-390-dark.png) |
| Dark production landing | [iPhone landing](screenshots/simulator/iphone17-landing.png) |
| Light and lightweight | [Light](screenshots/widget/landing-light.png), [lightweight](screenshots/widget/landing-lightweight.png) |
| Scope selector and composer | [Chapter selector](screenshots/simulator/iphone17-context.png), [multiline composer](screenshots/simulator/iphone17-composer.png) |
| Progress and completed answer | [Actual demo request stages](screenshots/simulator/iphone17-streaming.png), [answer](screenshots/simulator/iphone17-answer.png) |
| Numbering and expanded evidence | [Numbered and expanded cards](screenshots/widget/numbered-expanded-evidence.png), [native evidence](screenshots/simulator/iphone17-expanded-evidence.png), [original PDF page](screenshots/simulator/iphone17-original-page.png) |
| Bangla and math | [Bangla answer and numerals](screenshots/widget/bangla-answer.png), [canonical equation on its original source](screenshots/widget/mathematical-source.png) |
| 200% type and tablets | [360 × 640](screenshots/widget/bangla-200.png), [768 × 1024](screenshots/widget/tablet-portrait.png), [1366 × 1024](screenshots/widget/tablet-landscape.png) |
| Photo workflow | [Device-local disclosure and actions](screenshots/simulator/iphone17-photo.png) |
| Failure states | [Offline](screenshots/widget/offline.png), [citation denied](screenshots/widget/permission-denied.png), [withdrawn answer](screenshots/widget/withdrawn-answer.png) |

Widget renders use the actual widgets and bundled fonts at controlled viewport sizes. Failure-state renders use local scripted fixtures. They do not depict live accounts or external titles. The bundled equation is quoted from the existing source rather than added to a prepared response. A long-answer test also exercises the unchanged equation string in the Teacher reading surface at 200%.

The 390 × 844 light phone and 430 × 932 Bangla phone complement the 360 × 640 configurations. Earlier 320dp, landscape and high text-scale checks remain. Bangla conjuncts, numerals and mixed scripts were inspected. At 200%, the rest of a long context or answer remains in the scrollable reading area. Tests exercised semantic taps, keyboard focus, the 48dp target guideline, reduced motion and contrast. Native VoiceOver, TalkBack and a physical camera capture were outside this run. The Android build passed; Android runtime visuals and physical-device performance still need device evidence.

The Sorvo page was unavailable from the browser tool. The local Celestial Scholar and production UI-03 renders provided the verified visual references.
