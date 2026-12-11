# QA-01 academic delivery review

**Scope.** This review checks what the repository and the local machine actually contain for the CSE 464 submission. Nothing was created, signed, uploaded or attributed on anyone's behalf.

Academic readiness is assessed separately from engineering approval and from public release. Being ready for academic submission is not permission for a production release or for NCTB activation.

**Verdict for academic submission: not ready.** The software and documentation support an emulator-based demonstration. The team-owned deliverables below are missing or unverifiable. This agrees with UI-07's own checklist, and the audit found no item it overstated.

| Deliverable | Evidence found | Status |
|---|---|---|
| Signed Android APK | `apksigner verify --print-certs` on `Adhyay-AI-Instructor-Demo/builds/Adhyay-demo-debug.apk` → `CN=Android Debug`. No release keystore in the repository (correct). `gh release list` is empty. Release signing is wired to an owner-held `key.properties` and fails closed without it. | **Missing**: needs the team's own key, a signed release APK, its checksum and a link |
| Figma View link | No `figma.com/(file\|design\|proto)/` URL anywhere in `docs/` or the README. `docs/design/figma/` has a transfer guide and checklist. UI-07 notes its exported tokens predate Aurora Forest. | **Missing** |
| Final project report | `docs/report/` has DOCX, Markdown and PDF. The PDF is **16 pages** (`mdls kMDItemNumberOfPages`); the outline asks for 10–15. | **Draft**: shorten, fill the team and instructor fields, final test numbers and links |
| Architecture diagrams | `docs/architecture/` and the README architecture section | Present |
| Database schema / ER | `docs/data-model.md`; Alembic migrations under `services/api/migrations` | Present |
| API documentation | `contracts/openapi.yaml`, generated from `contracts/build.py` (CI checks drift) | Present |
| Team contribution history | `git shortlog -sn --all`: 147 commits as one author name and 42 as a second spelling. These map to three author emails, all belonging to a single person: one personal address plus GitHub no-reply addresses. The repository has **one** collaborator. | **Not evidenced.** Git history shows a single contributor. Do not reconstruct or attribute contributions retroactively. Record each member's real work. |
| Genuine team reviews | `gh pr list --state all`: one PR (#1 `dev → main`, "Release v1.0.0"), **open**, with no recorded review. No feature-branch PRs into `dev`. | **Missing**: the outline requires reviewed PRs |
| Instructor demonstration | Running: API on 8016, Auth Emulator on 9199, iOS Simulator and Android emulator booted; `/ready` OK; launcher package present. See the note below. | **Working (emulator-based)** |
| Installation instructions | `README.md`, `docs/release/android.md`, `Adhyay-AI-Instructor-Demo/DEMO-GUIDE.md` | Present; refresh the screenshots and links for the submitted build |
| Project limitations | `docs/ui-07/REMAINING-RELEASE-GATES.md`, the D-R2.3 report and this audit | Present |
| Physical-device demonstration | No physical-device session evidenced. UI-06-R3 records the handset blocker. | **Pending** |

**Instructor demo operational note (QA01-L04).** The running instructor API (PID 21601) and Auth Emulator (PID 21482) execute from the **development checkout** `Adhyay-AI-publish`:
- the working directory, the `.venv` interpreter and `scripts/demo/instructor-firebase.json` all come from that checkout;
- they started at 12:13 on 2 December, before the R3 commit;
- they do not run from the permanent package's pinned `runtime/`, which the demo guide describes as "the version already running".

The backend source is identical today:
- `services`, `contracts`, `uv.lock` and `alembic.ini` show no differences between `runtime/` and the checkout;
- no backend files changed from `0af21ce` to `f362a8c`.

The risk is operational. A branch checkout or `uv sync` in `Adhyay-AI-publish` would change code under a live demonstration, and `STOP_ADHYAY_DEMO.command` will not stop that session, as the guide states. Before the assessed demonstration, restart from `START_ADHYAY_DEMO.command` and leave the development checkout untouched. The audit did not interrupt the session.
