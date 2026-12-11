# QA-01 release gate matrix

Four separate decisions, judged on the evidence in this audit. Passing one never implies another.

| Decision | Status | Blocking evidence |
|---|---|---|
| **Independent engineering approval** | **Not granted: `QA_01_CHANGES_REQUIRED`** | QA01-H01 (certifi on the production TLS path), QA01-M01 (learning API coupled to demo mode), QA01-M02 (claim support accepts negated claims on the generative path). Remediate, then re-verify. |
| **Academic submission** | **Not ready** | Debug-signed APK only; no Figma View link; 16-page report against 10–15; Git history shows a single contributor; no reviewed PRs. See ACADEMIC-READINESS-REVIEW. |
| **Physical-device verification** | **Pending** | No profile-mode handset run, no spoken TalkBack/VoiceOver, no hardware camera, privacy snapshot or offline run in evidence. UI-06-R3 records the handset blocker. Simulator evidence is functional only. |
| **NCTB activation** | **Not authorised and not assessed for activation** | No NCTB rights grant exists (the default-deny rights engine would refuse it). This audit used self-authored content only. Engineering approval, even once granted, would not authorise activation. |
| **Public release** | **Blocked** | All of the above, plus: no production Firebase project (`auth_mode=firebase` never exercised), no trusted HTTPS backend, release signing, store listing, and QA01-M01. |

## Gate detail

| Gate | Requirement | Evidence in this audit | State |
|---|---|---|---|
| G1 Tests reproduce | Flutter 669 + 4 skipped; goldens 189 within; backend 615 | Reproduced exactly (TEST-INVENTORY-VERIFICATION) | ✅ |
| G2 Tests protect | Security guards fail the suite when broken | Mutation results in ADVERSARIAL-TEST-RESULTS | See the mutation table |
| G3 Live behaviour on an isolated stack | The four opt-in live tests, plus independent HTTP probes | ADVERSARIAL-TEST-RESULTS | See there |
| G4 Dependencies | No applicable advisory on a shipped path | certifi advisory (H01) | ❌ |
| G5 Production auth | Real Firebase project, signed tokens, revocation | Not provisioned | ❌ (pending) |
| G6 Production API surface | Learning routes served outside demo mode, with body limits | QA01-M01 | ❌ |
| G7 AI grounding | Generated claims cannot invert their evidence | QA01-M02 (dormant while the OpenAI tutor is off) | ❌ before enabling generative tutoring |
| G8 Accessibility on devices | Spoken TalkBack/VoiceOver, external keyboard | Pending; dark status-bar icons on the Teacher after text input (QA01-L08) | ❌ (pending) |
| G9 Performance on devices | Profile-mode handset baseline | UI-06-R2 simulator evidence preserved; no physical run | ❌ (pending) |
| G10 CI | CI green on the integrated branch | Last CI run 28 Nov 2026 on `dev`. UI and D-R2 work never ran in CI (QA01-L05). | ❌ |
| G11 Repository hygiene | Private; no secrets in tree or history; no pushes | Verified | ✅ |
| G12 Instructor demo | Demo running and isolated from QA | Running (`/ready` OK, emulator devices booted). Runs from the dev checkout (QA01-L04). | ✅ with the operational note |

Revocation while offline is **not instantaneous**. A disconnected device keeps showing a downloaded book under the offline policy until it next reaches the server. Online, revoked content can stay on an open screen for up to `accessFreshness` (default 120 s) plus `accessDeadline` (10 s). Rooted or jailbroken devices can read application storage and defeat app-switcher and backup protections. These are documented design limits, not defects.
