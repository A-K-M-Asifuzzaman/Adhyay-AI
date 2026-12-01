# Visual QA

The iPhone 17 run used the real Practice routes, Firebase Auth Emulator, a disposable PostgreSQL database and local FastAPI. Its English demonstration assessment produced a real recorded result of 0 of 6 correct, with two answers entered. The widget captures show separately labeled fixture cases for a one-correct result, a pending POST and controlled failure states.

| Review state | Evidence |
| --- | --- |
| Exact prior Practice baseline | [UI-04 reference](screenshots/baseline/practice-ui04-390-dark.png) |
| Hub and chapter selection | [Native hub](screenshots/simulator/iphone17-practice-hub.png), [assessment selection](screenshots/simulator/iphone17-assessment-selection.png) |
| Question and selected answer | [Open question](screenshots/simulator/iphone17-question.png), [selected option](screenshots/simulator/iphone17-selected-answer.png) |
| Navigation, review and submission | [Native question map and review](screenshots/simulator/iphone17-question-map-review.png), [confirmation](screenshots/simulator/iphone17-confirm.png), [pending submission fixture](screenshots/widget/submission-pending.png) |
| Result and precise outcome counts | [Native result](screenshots/simulator/iphone17-result.png), [correct and incorrect fixture outcomes](screenshots/widget/tablet-landscape-result.png) |
| Numbered source evidence | [Expanded excerpt](screenshots/simulator/iphone17-expanded-evidence.png), [original PDF](screenshots/simulator/iphone17-original-page.png), [430dp detail fixture](screenshots/widget/numbered-result-evidence.png) |
| Academic Intelligence | [Native dashboard](screenshots/simulator/iphone17-analytics.png), [reading activity](screenshots/simulator/iphone17-reading-history.png), [topic evidence and revision suggestions](screenshots/widget/analytics-landscape.png) |
| Empty, offline and authorization-denied | [Empty](screenshots/widget/progress-empty.png), [offline](screenshots/widget/progress-offline.png), [assessment denied](screenshots/widget/assessment-denied.png) |
| Bangla and 200% type | [360 × 640 Bangla, light at 200%](screenshots/widget/practice-bangla-200.png) |
| Light and lightweight | [390 × 844 light](screenshots/widget/practice-light.png), [360 × 640 lightweight](screenshots/widget/practice-lightweight.png) |
| Tablet | [768 × 1024 portrait question and map](screenshots/widget/tablet-portrait-question-map.png), [1366 × 1024 landscape](screenshots/widget/tablet-landscape-result.png) |
| Actual motion | [Trimmed iPhone recording](motion/ios-learning-arena.mp4) |

Production widgets were rendered at 360 × 640, 390 × 844, 430 × 932, 768 × 1024 and 1366 × 1024. Earlier 320dp and 200% references were retained as comparison cases. The twenty-question test includes mixed Bangla, conjuncts, long options and a Unicode chemical equation, and exercises end-to-end question navigation at 200%. Radio selection was driven with keyboard focus and Space. Android touch target tests, reduced-motion behavior and the existing design-surface contrast tests passed. Icons and text both convey outcomes.

At 200% the main content remains scrollable, with tablet details arranged in reading order. Some above-fold captures show only the introduction or part of a long body. The native recording uses an iPhone simulator. Android runtime visuals, physical VoiceOver and TalkBack and real installed-device behavior remain unverified.
