# Seven-minute demonstration script (CSE 464 viva)

Runs on the permanent instructor demo:

- API on port 8016 and Auth Emulator on 9199;
- AVD `Adhyay_Demo_Android`;
- the pinned debug APK (see `Adhyay-AI-Instructor-Demo/DEMO-GUIDE.md`).

Every step below is a step of `docs/demo/runbook.md` that was verified on the emulator. **The AI Teacher in this demo is the extractive teacher. Say so.** Live AI is off until it has been independently reviewed and activated (see the optional segment).

| Time | Show | Say (one or two sentences) |
|---|---|---|
| 0:00 | Title, then launch the app | "Adhyay lets a Class 6–10 student read their own textbook and ask questions that are answered only from it, with the page cited." |
| 0:30 | Sign in (runbook 1); show the wrong-password error | "Firebase Authentication; the backend verifies the token on every request, so one learner can never read another's data." |
| 1:00 | Choose class, book and chapter (2–4) | "Everything is scoped: the teacher only searches the chapters chosen here." |
| 1:30 | Reader: section text beside the original page; pinch to zoom (5) | "Printed page numbers differ from PDF pages; we map them, so a citation opens the page the student sees in class." |
| 2:15 | AI Teacher: "Describe the two changes of state." (6–7) | "Retrieval finds the passages; each sentence carries a numbered citation. This build shows prepared textbook answers, labelled as such." |
| 3:00 | Tap a source: printed page label, "quote matches this page exactly", highlighted span (8) | "The quote is checked character for character against the stored page before it is shown." |
| 3:30 | Ask "Who won the last cricket world cup?" (9–10) | "Not in the book, so it refuses instead of guessing; no model is called." Do **not** use "Why is the sky blue?" on the Science and Maths book: in extractive mode, the word "sky" pulls up the water-cycle page (seen on 4 Dec 2026). |
| 4:00 | Practice on the **Water changes** book (only that book has practice questions): start, answer, review, submit, result (11–12) | "Graded on the server; the answer key never reaches the phone." |
| 5:00 | Progress (13) | "Counts of what was read and practised: not a claim of mastery." |
| 5:30 | Download, stop the API, reopen the page offline (14–15) | "Offline reading is our local-storage native feature; the camera is the second one." |
| 6:15 | Close: architecture in one breath, then the limits | "Flutter, FastAPI, PostgreSQL, hybrid retrieval and a checked live mode that is built but off pending independent review. Content is self-authored; NCTB books wait for permission." |
| 7:00 | Stop | Take questions (`viva-qa.md`) |

## Optional live segment (only if live mode has been independently reviewed and activated)

It replaces 4:00–5:00 and runs on a **separate** live stack, never on the instructor demo. Use questions with known outcomes from the live evaluation:

- "How do the lungs take in oxygen?" Expect state A, a checked AI explanation citing page 22.
- "জোয়ার-ভাটা কেন হয়?" Expect state A, citing page 21.
- "Who was the first President of Bangladesh?" Expect state C, an honest "not found".

Say:

- "Each sentence was checked against the cited pages before it appeared; the label says 'checked', not 'correct'."
- "If the budget or the provider fails, the student gets the textbook's own words."

## If something goes wrong

Follow the runbook's failure table:

- **API down:** do the offline steps.
- **Slow emulator:** use the recorded screenshots, and say they are recordings.
- **A refusal:** say the system refuses rather than guesses.
