# Assessment UX architecture

Aurora Learning Arena is the actual Practice route in the existing GoRouter shell. It uses the Forest palette, a static Aurora backdrop, strong glass for the introductory card, and solid surfaces for reading questions and explanations. The header reveal settles once. Reduced motion and lightweight appearance disable optional motion. The assessment working area uses Material keyboard, radio and focus behavior.

| Production capability | UI-05 behavior |
| --- | --- |
| Discover chapter practice | Uses the current authorized online catalogue and exactly the selected book revision. The server still creates a set and chooses its items. No question count is shown for a new set before it exists. The app continues to disclose the self-authored demonstration. |
| Start, resume and review | The existing create and start endpoints retain their logical idempotency keys. History renders the recorded count and date and opens the matching attempt or saved result when the server supplies authorized chapter titles. Unsubmitted selections remain in memory for that learner. No draft persistence was added. |
| Answer | Uses the existing question order and option IDs. The screen shows one prompt, accessible radio choices, Previous and Next, an answered-count progress bar and Review. Moving between questions keeps the same selections. |
| Map and review | Phones use the existing full review view, with numbered, status-labeled jumps. At ordinary text scales a tablet can see the question and map side by side. Large type stacks the workspace. Review shows answered and unanswered counts. The existing confirmation describes the effect of submitting unanswered questions. |
| Submit and retry | Reuses the existing submission controller. A pending request disables the submit action. The confirmed response leads to an independently fetched, authorized result. Recoverable failures keep selections and the logical submit key. Submitted attempts reopen their saved result. |
| Result and rationale | Shows the server's grade, the rounded percent, correct and incorrect counts and exact selected answers. An incorrect or unanswered item exposes the answer key and existing rationale only after grading. The view groups outcomes into two columns when width allows. |
| Evidence | Uses the same expandable evidence plate as AI Teacher. Numbering is local to each question's actual citations. Passage and attribution come from that record, and the action opens its original source with the exact revision. |
| Revise or practise again | Existing actions open an authorized section or start a new attempt for the same assessment. |
| Academic Intelligence | Uses the existing progress report for recorded events, recent submitted scores, chapter evidence and suggested rereading. The catalogue and bookmark are consulted for links, with an exact active book and revision match. |

The app keeps the existing light and dark designs and standard route paths. Practice evidence opened from a result adds an optional attempt reference to the existing source route, so an open source or PDF zoom can follow the same result access check. The app shell continues to own app-switcher privacy.
