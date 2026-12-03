# Academic delivery preparation

**Scope:** this prepares the remaining work; it does not perform it.
- No teammate work, reviews, Figma links or signing keys were created.
- Every item below needs a genuine action by the named people.

## 1. Final report: 16 pages → 15 or fewer

**Source:** `docs/report/REPORT.md` (4,229 words), built by `build_report.py` into DOCX and PDF. Page 16 holds §15 *Future work*, §16 *Conclusion* and the references, so about 280 words must go.

| Candidate | Where | Suggested change | Words saved (approx.) |
|---|---|---|---|
| §5 "UI/UX: the Jamdani design system" | pp. 8–9 | **This section must be corrected anyway.** The app uses the **Aurora Forest** design system (UI-02 to UI-07), not Jamdani. A rewrite to a short Aurora description can also shorten it. | 100–200 |
| §10 Implementation methodology (phase table) | p. 14 | Replace the phase table with 3–4 sentences | 150–250 |
| §8.2 Banglish and mixed-script retrieval | p. 13 | Keep the result, drop the mechanism detail | 80–120 |
| §12 Challenges and solutions | p. 15 | Keep the 4 most important | 80–150 |
| §14 Known limitations + §15 Future work | p. 16 | Merge into one section | 60–100 |
| §2 Technology stack table | p. 4 | Remove rows already explained in §3 | 40–80 |

Shortening is the team's editorial decision. The report also needs the confirmed team roles in §13 (*Individual contributions*), written by the team.

## 2. Figma design: inventory from the real Aurora screens

`docs/design/figma/screens/` holds **Jamdani-era** captures, which are outdated. Build the Figma file from the Aurora captures in `docs/ui-07/evidence/screens/`:

| Frame group | Captures (iOS unless noted) |
|---|---|
| Sign-in | `ios-sign-in` |
| Class, book and chapter choice | `ios-class-selection`, `ios-book-selection`, `ios-chapter-sheet` |
| Dashboard | `ios-dashboard`, `ios-lightweight-dashboard`, `android-lightweight-dashboard` |
| Library | `ios-library` |
| Reader and source | `ios-reader`, `ios-source-page`, `ios-pdf-zoom`, `android-pdf-zoom` |
| AI Teacher | `ios-teacher`, `ios-teacher-answer`, `ios-teacher-evidence`, `android-teacher-keyboard` |
| Practice | `ios-practice`, `ios-practice-choice`, `ios-practice-review`, `ios-practice-result`, `ios-result-footer`, `android-practice-result` |
| Progress | `ios-progress`, `android-progress` |
| Photo question | `ios-photo` |
| Profile | `ios-profile`, `android-profile` |
| Light theme | `ios-light`, `android-light` |
| Offline | `ios-offline-b2-11-offline-learn`, `ios-offline-b2-12-offline-reader`, `ios-offline-b2-13-offline-pdf`, `android-offline-b2-13-offline-pdf` |

**Team actions:**
1. Create the Figma file in a team account and import these frames.
2. Add the Aurora tokens (colours and type) from the code (`apps/mobile/lib/design/aurora/`).
3. Set the share setting to "anyone with the link can view".
4. Paste the View link into the README and the report.

## 3. Team-signed APK

The procedure already exists: `docs/release/android.md`. The release build fails closed without `apps/mobile/android/key.properties`, which is git-ignored and owner-held.

1. The owner creates the team keystore (`keytool -genkeypair …`) and stores it outside the repository, with a backup.
2. The owner writes `android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`). It must never be committed.
3. Run `flutter build apk --release`.
4. Run `apksigner verify --print-certs`. The signer must **not** be `CN=Android Debug`.
5. Install on a physical phone and run the demo path.

## 4. Genuine teammate work still open

| Task | Suggested owner | Evidence it is real |
|---|---|---|
| Figma file and View link (§2) | a teammate | Figma version history under their account |
| Report shortening, §5 Aurora rewrite, §13 roles (§1) | the team | Commits under each author's own GitHub identity |
| Physical-device run: Android and iPhone, status bar, keyboard, TalkBack, VoiceOver | a teammate | Their photos or recordings and notes |
| PR reviews (§5) | each teammate | GitHub review records |
| Viva sections (§6) | each member presents their own part | — |

## 5. Reviewed pull requests

Currently: **1 PR (open, 0 reviews); 1 collaborator.**

**Requirements:**
- each teammate is added as a repository collaborator by the owner;
- work is done on feature branches, with PRs into `dev`;
- each PR has at least one teammate review with written comments, then an approval;
- the owner merges, after CI passes on GitHub (needs a push);
- no review is written or simulated by an AI assistant.

## 6. Viva and demonstration checklist

**Before the session:**
- close other heavy apps;
- check `sysctl vm.swapusage`;
- no local models.

**Demo stack:**
- `START_ADHYAY_DEMO.command`, then `CHECK_ADHYAY_DEMO.command`;
- iOS simulator "Adhyay UI-06 Audit Phone";
- Android `Adhyay_Demo_Android`, with the four `adb` commands from `DEMO-GUIDE.md`. Dismiss any first-boot dialog.

**Path (about 6 minutes):**
1. Sign in.
2. Class 6 → English → Water Changes.
3. Reader, then the original PDF (zoom, return).
4. AI Teacher: "Describe the two changes of state." The answer cites 2 pages; open the evidence.
5. Practice: answer, submit, graded result.
6. Progress.
7. Offline reading.
8. Switch to Bangla.
9. Background and resume (privacy cover).

**If the API stops:** run `START_ADHYAY_DEMO.command` again. It restarts only the API; accounts are kept.

**Questions to prepare** (see also `docs/course/viva-qa.md`):
- why answers are only verified excerpts today;
- how citations are verified;
- default-deny rights;
- why generated answers are not enabled yet (the verification evidence);
- the test numbers (backend 763, Flutter 674 + 189 goldens, native journeys).

Say plainly what is a demonstration:
- self-authored content;
- local emulator authentication;
- debug builds unless the team key is used.
