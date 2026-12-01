# Aurora Intelligence in the production app

The existing AI Teacher destination now opens the Aurora Forest workspace through the same GoRouter tab. No showcase route or secondary Teacher implementation is involved.

| Existing capability | Presentation |
| --- | --- |
| Ready to ask | A single settling orb, localized welcome, learning context, composer and prepared sample questions. The disclosure is visible before submission. |
| Scope from Home or Reader | The learning context card resolves the active, authorized book revision and chapter. Its picker lists only chapters from that outline. The back-to-reading action still opens the recorded place when it is in the current outline. |
| Question and answer | The learner's multiline question has a separate heading. Claims, original whitespace and limitations appear in an opaque reading card. |
| Work in progress | Actual tutor stage events drive the step list. Stop precedes any unchecked sample draft. No placeholder answer or simulated token typing. |
| Follow-up and recovery | Ask a follow-up focuses the composer. Edit question restores the earlier wording. Try again uses the original turn attempt. One turn is presented at a time. |
| Evidence | Numbered claim links match expandable citation cards. Phone layouts put the sources after the answer. Tablets at normal scaling place them beside it. |
| Photo question | The real camera and image-library route retains its preview, notes, save, recover and delete operations. A local-only notice discloses that the Teacher cannot read the photos. |

At large scales, the disclosure and learning context precede the welcome. Tall reading surfaces scroll above a pinned composer, and the evidence column stacks when there is insufficient room. The existing Forest backdrop is static and isolated. The orb and a new question reveal once. Optional motion and expanding cards honor lightweight mode and reduced motion. Protected states replace their contents immediately.

The photo workspace is keyed by the current learner. A late picker result for a disposed workspace is discarded. The existing per-account file store and photo deletion are the persistence layer.
