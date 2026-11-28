# Team contribution workflow (CSE 464 §2.1, §6.1, §8.1)

**Goal:** genuine, attributable contributions through reviewed pull requests. This means:

- no rewritten history;
- no borrowed accounts;
- no commits made only to raise a count.

## 1. Repository state today (verified 2026-11-28)

| Fact | Detail |
|---|---|
| Local integration branch | `integration/unified` holds all built work (100+ commits) |
| `main` and `dev` | Both still at the first commit, `0c54fbb` (2026-10-14) |
| Pull requests | None |
| Remote | `origin` = `https://github.com/A-K-M-Asifuzzaman/Adhyay-AI`. The **push URL is deliberately disabled** in this working copy (`disabled://adhyay-phase-zero-no-push`) |
| GitHub state | Unknown from here: there are no remote-tracking branches, so the remote has not been verified |
| Authorship | Commits come from two identities of the repository owner. |
| CI | `.github/workflows/ci.yml` runs on pushes to `main`, `dev`, `feature/**`, `fix/**` and on pull requests |

**Rules:**

- Keep this history exactly as it is. Never rebase, squash, amend or change author fields on existing commits.
- The owner's work is the owner's. Other members' contributions are what they genuinely add from now on.

## 2. One-time setup

### Owner: publish the existing work

Do this only after you decide to push.

```sh
cd Adhyay-AI
git remote set-url --push origin https://github.com/A-K-M-Asifuzzaman/Adhyay-AI.git   # re-enable push
git fetch origin                                     # see what GitHub actually has
git log --oneline origin/main -3 ; git log --oneline origin/dev -3   # compare before pushing
git push origin integration/unified                  # publish history unchanged
git push origin dev main                             # only if GitHub lacks them; never --force
```

Then, on GitHub:

1. Settings → Branches → protect `main` and `dev`:
   - require a pull request;
   - require **1 approving review**;
   - require the CI status check.
2. Add every team member as a collaborator.

The owner opens the first PR: **`integration/unified` → `dev`**, titled "Integrate Phases 0–B4". A teammate then reviews it for real. The reviewer:

- reads the PR description and the B4 completion report;
- checks out the branch and runs `flutter test` and `uv run pytest`, or confirms CI is green;
- runs the app using `docs/demo/runbook.md`;
- leaves comments, then approves.

**A rubber-stamp approval is not a review.**

### Each member

```sh
git clone https://github.com/A-K-M-Asifuzzaman/Adhyay-AI.git && cd Adhyay-AI
git config user.name  "Your Real Name"
git config user.email "<the email of YOUR GitHub account>"   # so commits link to your profile
git switch dev
```

Prerequisites are in `README.md` (Flutter 3.44, Python 3.12 with uv, PostgreSQL 16, Firebase CLI).

## 3. Genuine tasks that remain

Each needs a real outcome. Pick what you will actually do.

| Task | Branch | Owner role (suggested) | Done when |
|---|---|---|---|
| Build the Figma file | — (Figma, own account) | UI/UX | `docs/design/figma/FIGMA-DELIVERY-CHECKLIST.md` complete; View link added in a `docs/figma-link` PR |
| Physical-device test on an Android phone and an iPhone (or Android only), including a **real camera capture** | `docs/physical-device-results` | QA | `docs/demo/physical-device-checklist.md` filled with real results and photos |
| Final report: individual contributions, team and instructor fields, review of every section | `docs/final-report` | All, one editor | `docs/report/REPORT.md` updated and the PDF rebuilt |
| README: team table, roles, GitHub profiles, APK and Figma links | `docs/readme-team` | Team lead | Fields filled |
| Signed release APK | `release/v1.0.0` (no code changes expected) | Release / owner | `docs/release/signing.md` steps done; signature verified; APK on GitHub Releases |
| Make the backend journey's "From 2 pages" assertion independent of the retriever setting (it fails only against the hybrid demo retriever) | `fix/journey-test-retriever` | QA | Test passes against both retrievers; explain the change in the PR |
| Optional feature (outline §2.3 "recommended"): Google Sign-In | `feature/google-sign-in` | Backend / frontend | Works on the emulator or a production Firebase project; tests added |
| Optional: upgrade `firebase_auth` / `firebase_core` to versions without the Kotlin Gradle Plugin warning | `chore/firebase-kgp` | Mobile | Build warnings gone; all tests and the device journey pass |
| Instructor terminology review: copy approved rows into `teacher_approved` | `data/teacher-terminology` | Whoever receives the form | Each row cites reviewer and date; `test_terminology.py` passes |

**Not acceptable:**

- whitespace or comment-only commits;
- splitting one change into many commits;
- committing someone else's work under your name.

## 4. Per-task commands

```sh
git switch dev && git pull --ff-only
git switch -c docs/physical-device-results        # one branch per task
# … do the work, run the checks …
cd apps/mobile && flutter analyze && flutter test && cd ../..
uv run pytest -q                                    # if backend files changed
git add <the files you changed>
git commit -m "docs: record physical-device results on <phone model>"   # conventional commit
git push -u origin docs/physical-device-results
gh pr create --base dev --fill                      # or open the PR on github.com
```

**Reviewer** (a different member, from their own account):

```sh
gh pr checkout <number>     # run it, read it
gh pr review <number> --comment --body "…"         # questions or requests
gh pr review <number> --approve --body "Ran flutter test (338 passed) and the demo runbook steps 1–10 on <device>; changes match the description."
```

**Merge** after approval and green CI: on GitHub, "Create a merge commit", which keeps the history. Then delete the branch.

## 5. Release: `dev` → `main`

Follow [`RELEASE-CHECKLIST.md`](RELEASE-CHECKLIST.md). Open the PR `dev → main` titled "Release v1.0.0", have it reviewed by a teammate who did not author most of it, then merge:

```sh
git switch main && git pull --ff-only
git tag -a v1.0.0 -m "CSE 464 submission"
git push origin v1.0.0
gh release create v1.0.0 adhyay-v1.0.0-release-signed.apk --title "Adhyay v1.0.0" \
  --notes-file docs/PHASE-B4-R1-FINAL-SUBMISSION-HANDOFF.md
```

## 6. Honest attribution in the report

In §13 "Individual contributions", each member lists only what they did, with PR links. Work done before the team joined stays credited to its actual authors: the owner, with AI assistance as recorded.
