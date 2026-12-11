# AppQuest 2.0 demonstration plan (I-01A)

**Only working capabilities are shown.** Anything not yet working is said so on screen.

## What is real today

| Capability | State |
|---|---|
| Aurora 3.0 app (UI `0a89830`, U-01–U-02E) | Built and tested with fixtures (578 non-golden tests + 66 goldens). Runs against the real backend without code changes: it uses only unchanged endpoints. **Rehearse once** with the library API before the demo. |
| NCTB discovery | 162 official PDF books listed; 160 can be added to a learner's library and used by the AI Teacher; 2 are link-only |
| Textbook-grounded AI Teacher | Real NCTB pages, verified citations, English, Bangla and Banglish, seven learning modes (live API checks 38/38) |
| Maths | Deterministic step-by-step engine |
| Practice, exams, planner, flashcards, notes, analytics | Working on the self-authored demonstration question bank. **NCTB books have no practice questions yet.** |
| AppLink | Credentials and host are accepted by the real provider (`subscription/query-base` → S1000). **Subscriber registration fails on AppLink's side** (escalated; `subscription/send` returns E1951), so **no SMS is received or sent**. USSD is not provisioned. Outbound sending stays off. |

**Do not claim:**
- SMS or USSD working, or any delivered message;
- that the AppLink integration requirement is met by API connectivity alone;
- teacher-validated answers;
- all 198 catalogue listings available to the AI Teacher.

## Sequence (about 10 minutes)

Before going on stage:
1. `scripts/ops/check_services.sh` passes.
2. `scripts/ops/start_integration_stack.sh` is running.
3. The app is built with `ADHYAY_API_BASE_URL` pointing at the library API (:8301) and the Auth Emulator.
4. One warm-up question has been asked, so the first live answer is fast.

| # | Show | Say |
|---|---|---|
| 1 | Launch; Aurora 3.0 home, Bangla and English | "A learning app for Class 6–10, designed for Bangla and English." |
| 2 | Library → official NCTB catalogue for Class 7 | "Every 2026 NCTB textbook. The learner adds the official book; the app downloads it from NCTB and we match its fingerprint." |
| 3 | Add *Science* (Class 7, English); open a chapter and a page | "The book is now in this learner's library, and only theirs." |
| 4 | AI Teacher: "What is global warming?" → tap the citation | "Every answer quotes the textbook page, and the citation opens that exact page." |
| 5 | Follow-up: "Explain that more simply" | "Follow-ups stay on the same page; nothing is invented." |
| 6 | A Bangla book: "অবস্থান্তর মৌল কাকে বলে?", then Banglish "obosthantor moul kake bole?" | "Bangla and Banglish." |
| 7 | Test Me: "অবস্থান্তর মৌল নিয়ে আমার পরীক্ষা নাও।" → answer it | "The question is cut from the textbook sentence, and the reply is graded against it." |
| 8 | Guide Me: hints, then "Show me the answer" | "Hints first; the answer only when the learner asks." |
| 9 | Maths solver: `2x + 5 = 17` | "Exact steps, not a guess." |
| 10 | Practice set and analytics (demonstration bank) | "Practice, mastery estimates and a study plan. Demonstration questions; NCTB question banks come next." |
| 11 | AppLink slide: architecture, plus the live `query-base` S1000 result | "Our AppLink app is approved for testing and its API accepts our credentials. Registration is blocked on the provider's side and escalated, so SMS is not live yet." |

## Fallback (no AppLink, no network)

- **Everything in steps 1–10 runs on this laptop:** local models, PostgreSQL, Qdrant, the Auth Emulator. The NCTB PDF download in step 2 needs the internet; for an offline demo, add the book before going on stage.
- **If the library API is down:** switch the app to the demo stack (`:8000`, self-authored books) and say so. The flow is the same, with demonstration content.
- **For AppLink:** show the recorded evidence (provider responses, support escalation) instead of a live call. Never use a mocked SMS as if it were real.

## Risks

- **First answer after a server start:** about 2 s on an idle machine. It can exceed the 15 s turn timeout if a heavy job runs at the same time, so warm up first and run nothing else during the demo.
- **The external SSD must stay connected** (worktrees and PDFs).
- **Answers are exact textbook sentences.** Some pages are sparse (few examples), and Arabic-script text in Islamic Studies is weak.
