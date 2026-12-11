# H-01: AppLink integration (implementation report)

**Branch:** `feature/appquest-omnichannel-learning`, from `a019606`.

**Verdict: H01_IMPLEMENTED_AWAITING_PROVISIONING.** The SMS and USSD learning services are built and tested against the published AppLink contract. The owner's AppLink account has **no application yet**, so no real provider request has been possible.

## SMS learning engine (Priority A)

**Code:** `services/api/applink/` (`provider.py`, `channel.py`).

**Flow:** the learner texts the short code. AppLink posts the MO to `/applink/<token>/sms/receive`. Adhyay acknowledges with `S1000` at once, processes the message in the background, and replies through `POST /sms/send`.

| Command | What happens (real services, no scripted replies) |
|---|---|
| `HELP`, `START`/`JOIN` | Usage; opt in |
| `LANG BN` / `LANG EN` | Switches between the Bangla and English editions and the reply language |
| `CLASS 6` | Classes that have telecom-eligible books (today: Class 6) |
| `SUBJECT`, `SUBJECT n` (also `LEARN`) | Subjects are chapters with checked questions: Science and Mathematics (বিজ্ঞান and গণিত) |
| `QUIZ`, `NEXT` | An adaptive pick from the 140-question bank (`learning.choose`). Each question is a real one-question assessment and attempt for that learner. |
| A–D, T/F, a number or a word | Graded by the app's own grader (`practice.grade`) and recorded in the BKT learner model (`learning.observe`). Feedback gives the right answer, the book's explanation and the page. |
| `SCORE` | Answered and correct counts, plus the weakest concept to practise next |
| `ASK <question>` | A maths problem goes to the safe solver. Otherwise local retrieval answers with the page's best-matching sentence and the one before it, plus the page number. No generation, no paid call. |
| `DAILY ON/OFF` | Stores the preference. Daily sending is not scheduled yet: it needs approved outbound volume. |
| `LINK <code>` | Links the phone to an app account (below) |
| `STOP` / `UNSUB` / `OFF` | Opt out. Nothing more is sent until `START`. |

**Message length and encoding:**
- English replies are capped at 3 GSM-7 parts (459 characters).
- Bangla is UCS-2: replies are capped at 3 × 67 characters.
- Bangla delivery over AppLink SMS is **unverified** (the docs do not mention Unicode).

## USSD (Priority B)

- **Flow:** `/applink/<token>/ussd/receive` receives `mo-init` and `mo-cont`. Screens go back through `/ussd/send` with the same `sessionId`, as `mt-cont`, and `mt-fin` to close.
- **Menu:**
  - daily quiz;
  - choose subject;
  - my score;
  - back (9);
  - exit (0).
- **Session rules:**
  - sessions persist in PostgreSQL and expire after 2 idle minutes;
  - the database work involves no retrieval or AI.
- **Text:** plain ASCII (`encoding 440`) with at most 160 characters per screen, so USSD uses the English edition.
- **Isolation:** USSD keeps its own subject and pending question, separate from the learner's SMS conversation, and a `sessionId` never crosses numbers.

## Unified profile and consent

- **Pseudonymous until linked:** a phone is learner `phone:<hash>` until linked. Its activity never appears in any account.
- **Linking:** the signed-in app asks for a one-time 6-digit code (valid 10 minutes, single use, at most 3 live codes). The learner texts `LINK <code>` from the phone; that SMS from the number is the ownership proof. Wrong codes are limited to 5 per number per hour.
- **After linking:** SMS and USSD practice is recorded under the account, so it feeds mastery, recommendations, analytics and revision.
- **Controls:** opt-out from the phone (`STOP`) or the app; opting back in only from the phone (`START`); a daily-quiz preference; unlinking.
- **Privacy:** the app shows only a masked number (last 3 digits) and the event history. Message bodies are never stored.

## App: "Adhyay Connect — Learn Without Internet"

**Location:** Practice → Learn without internet.

**What it shows:**
- the real service state;
- codes only once AppLink has assigned them;
- the commands, phone linking, the daily-quiz switch and opt-out;
- SMS and USSD history.

"Working" appears only after the network has actually accepted a message. Screens: `screens/`.

## Reliability

- **Contract:** typed models for every payload.
- **Requests and outcomes:**
  - 10 s request timeout;
  - `accepted` (S1000) is kept distinct from `DELIVERED` (the delivery report);
  - a timeout is recorded as **unknown and never resent**, and `E1601`/`E1603` are not retried automatically.
- **Callbacks:**
  - duplicates on `requestId` are ignored;
  - malformed or foreign payloads are acknowledged and dropped;
  - a processing failure gets one apology SMS (or USSD `mt-fin`).
- **Limits:** 30 MO per number per hour, and a daily cap on outbound SMS.
- **Secrets:** credentials only in the server environment; `password` never logged or shown in `repr`. Callbacks need the path token, and the source IP can be allow-listed.
- **Safe default:** with sending off (the default), replies are recorded as `not_sent`, never as sent.

## Content boundary

- SMS and USSD send only revisions that may be shown to learners **and** are self-authored fixtures, or that carry a third-party grant naming `applink`.
- No NCTB text can reach the telecom network without such a grant (tested).

## Tests

- **Backend:** 1,035 passed, including 13 AppLink tests that use the documented payloads.
- **Flutter:** 729 passed, 4 skipped, including 3 Connect screen tests and 2 evidence goldens.
- **Local contract transcript** over the real question bank: [local-contract-transcript.md](local-contract-transcript.md).

## Not done (and why)

- **Real provider verification:** there is no AppLink application, credentials, short code or public callback host. See [PROVISIONING-GUIDE.md](PROVISIONING-GUIDE.md) and [CALLBACK-DEPLOYMENT-GUIDE.md](CALLBACK-DEPLOYMENT-GUIDE.md).
- **Scheduled daily quiz sending:** it needs approved outbound volume.
- **Subscription, CaaS and OTP:** not used; Adhyay Connect is free.
