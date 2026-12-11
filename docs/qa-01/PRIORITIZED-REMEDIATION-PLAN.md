# QA-01 prioritised remediation plan

This is a proposal for **QA-01-R1**. Nothing here has been started, and each item needs owner approval. The order is set by risk, then by dependency and effort.

## Wave 1: engineering blockers (required for `QA_01_ENGINEERING_APPROVED`)

| # | Finding | Change | Files | Effort | Done when |
|---|---|---|---|---|---|
| 1 | **QA01-H01** certifi | `uv lock --upgrade-package certifi` to ≥ 2026.10.18; review the lock diff; add an OSV check of `uv.lock` and `pubspec.lock` to CI | `uv.lock`, `.github/workflows/ci.yml` | S | OSV query of both locks is clean; backend suite passes |
| 2 | **QA01-M01** demo-only learning API | Register reader, tutor, practice and progress handlers whenever authentication is configured. Keep demo content, the deterministic tutor and `X-Data-Status: mock` behind `demo_enabled`. Apply the 16 KiB body limit unconditionally. Document the production posture in the API docs. | `services/api/app.py`, `settings.py`, `docs/api.md` | M | New test: production settings register every learning operation, and a padded 20 KiB body → 422. Existing 615 tests pass. Mutants M01–M28 are re-run. |
| 3 | **QA01-M02** grounding polarity | Before any generative tutor: reject `model_cited` claims whose negation or comparison polarity differs from their excerpt, in English and Bangla (not/never/no/নয়/না/নেই; faster↔slower; more↔less; increase↔decrease). Or add an entailment step. Or present such claims as unverified paraphrase. | `services/api/grounding.py` | M | Parameterised negation, reversal and antonym cases return False; grounding suite passes; the deterministic demo is unchanged |

## Wave 2: protection gaps and visible defect

| # | Finding | Change | Effort | Done when |
|---|---|---|---|---|
| 4 | QA01-L02 | Add `docs/qa-01/adversarial/test_qa01_gaps.py` to `services/api/tests/` | S | Mutant M12 is killed (already demonstrated) |
| 5 | QA01-L07 | Add a padded-body test, from `adversarial/body_limit_probe.py` | S | Mutant M26 is killed |
| 6 | QA01-L01 | Flutter test: account A saves a reading place; switching to B shows none; switching back to A restores it | S | Mutant F11 is killed |
| 7 | QA01-L08 | Shell-level `AnnotatedRegion<SystemUiOverlayStyle>` from the theme brightness (and on pushed full-screen routes); re-assert after the keyboard hides | S | Native capture after typing in Dark shows light icons on iOS and Android (audit devices, never the instructor devices) |
| 8 | QA01-I04 | Unit case: a whitespace-containing bearer token → 401 before verification | XS | Mutant M21 is killed |

## Wave 3: operations, CI and hygiene

| # | Finding | Change | Effort |
|---|---|---|---|
| 9 | QA01-L03 | Destructive fixtures refuse database names that do not match a test pattern, plus a deny-list (demo and instructor databases) | S |
| 10 | QA01-L04 | Before the assessed demo, restart the instructor session from `START_ADHYAY_DEMO.command`; correct the demo guide's wording | S (owner timing) |
| 11 | QA01-L05 | CI: install `tesseract-ocr` and `poppler-utils`; skip budget (`-rs`, fail on unexpected skips); macOS golden job; `flutter pub get --enforce-lockfile`; SHA-pinned actions. Run CI on the integrated branch before any merge. | M |
| 11a | QA01-L09 | `start-demo.sh --instructor`: reuse a running emulator and start only missing services; document API-only recovery | S |
| 12 | QA01-L06 | `pytest` ≥ 9.0.3 at the next toolchain refresh | XS |
| 13 | QA01-I02, I03, I05 | Record renames in inventories; refresh `docs/testing.md`; restate R2 deltas as inconclusive | XS |

## Re-verification (QA-01-R2)

Independent of the implementer:
- re-run the full Flutter suite (expect 669 plus the new tests), the backend suite, the four live tests and `http_probes.py` on an isolated stack;
- re-run both mutation harnesses (expect all 39 killed, including F11, M12, M21 and M26);
- re-query OSV;
- capture the Teacher status bar natively on audit devices.

## Explicitly out of scope for R1

- UI redesign.
- Phase E / NCTB activation.
- Paid AI calls.
- Physical-device profiling (that is QA-02).
- Academic deliverables owned by the team: signed APK, Figma link, report, real contributions and reviews.
