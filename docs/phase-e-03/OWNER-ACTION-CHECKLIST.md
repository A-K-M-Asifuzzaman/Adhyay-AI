# Owner action checklist (minimum remaining actions)

In order of value for the academic release. Nothing here needs Claude, and nothing here may be faked.

| # | Action | Why | How | Time |
|---|---|---|---|---|
| 1 | **Create the team signing key and build the signed academic-demo APK** | The signed APK for assessment (§2.8) | `docs/phase-e-03/SIGNED-DEMO-BUILD.md` "Owner action" (`verify-apk.sh` must show your certificate) | 30 min |
| 2 | **Authorise the demo-stability migration** (or decline) | The API stops after sleep, most likely from the external disk | `docs/phase-e-03/DEMO-STABILITY-REPORT.md` "Migration procedure". Reversible | 15 min |
| 3 | **Arrange the independent review** | Required before any live AI | `docs/phase-e-03/INDEPENDENT-REVIEW-HANDOFF.md` | Reviewer: half a day |
| 4 | **Decide the history question before any push** | Personal email and spend amounts in history (some already on GitHub `dev`) | `docs/phase-e-02/REPOSITORY-PRIVACY-REPORT.md` Option A or B; snapshots via `scripts/privacy/release-snapshot.sh` | Decision |
| 5 | **Team items** | Figma file and link, physical-phone run, screenshot and report verification, contributions and reviewed PRs, viva preparation | `docs/course/TEAM-TASKS.md` (acceptance criteria per kind of work) | 1–3 days in parallel |
| 6 | **Report facts only you or the instructor have** | 13 placeholder lines remain: names and IDs, instructor, date, links, instructor confirmations, device results, contributions | `docs/report/REPORT.md`, then `python3 docs/report/build_report.py` (keep to 15 pages) | 1 hour |
| 7 | *(Only after 3)* **Live activation** | Optional for the academic release; the extractive teacher is complete | `docs/phase-e-03/LIVE-ACTIVATION-PREFLIGHT.md`; approve the smoke-test allowance separately | 1 hour |

**Not needed for the academic release:**

- live AI;
- NCTB books;
- production Firebase or HTTPS hosting;
- key rotation (you have chosen not to rotate the key now).
