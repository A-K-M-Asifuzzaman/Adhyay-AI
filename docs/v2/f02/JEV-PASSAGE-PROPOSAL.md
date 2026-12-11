# Proposal: Jev passage classification (not run; no new Jev request under this phase)

**Status.** Jev (`jev-1.14.0`, TypeSafe) stays optional and shadow-only. The 78-case question-only run of 6 December reached 74.4% question-type accuracy. The local decision path it shadows (rules plus the local cross-encoder and entailment model) serves learners today, and Jev replaces nothing.

**Question worth paying for.** Can Jev judge whether a retrieved **passage** answers a question, or contradicts its premise, better than the local cross-encoder and entailment model? The two places where local models are weakest:
- Bangla false-premise detection: 20% on holdout4;
- multi-page questions, where retrieval supplies only one of the needed pages.

## Design

| Item | Proposal |
|---|---|
| Cases | 60 new (question, passage) pairs, frozen before any call: 20 English, 20 Bangla, 20 Banglish. Half false premises or one-page-of-two, half answerable. Self-authored books only. |
| Comparison | The local path on the same pairs, run free, first. |
| Decision rule | Jev is considered for a fallback role only if it beats the local path by at least 15 points on Bangla premise handling with no rise in false corrections. Otherwise the experiment stops. |
| Budget | Request count and token bounds as in `f02_jev_shadow.py` (one reserve per case, one retry on 429/529). The ceiling goes to the owner in chat, not here. |

## Prerequisites (not met today)

1. A source-specific grant: `review grant --revision <self-authored revision> --use third_party_ai --processors openai,typesafe`. The self-authored books' current grant names `openai` only. The owner must decide whether to send self-authored passages to TypeSafe and record that decision with an evidence reference.
2. TypeSafe's data-handling terms for request content (retention and training use), recorded with the grant.
3. A separate spending approval for this run.

**Never NCTB.** No NCTB passage is in scope until NCTB grants third-party processing naming TypeSafe.
