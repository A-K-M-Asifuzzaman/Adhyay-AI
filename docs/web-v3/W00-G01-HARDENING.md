# W00-G01: governance and foundation hardening

This report covers the repository protections, two dependency upgrades, the golden test repair and the assessment of PR #20, done on 24 December 2026 before any 3.0 application work. Nothing here has been merged or deployed.

| Item | Value |
|---|---|
| Base | `dev` at `5ad28fbae8e9502410f0c000cc41fa91883ef7f7` |
| Branch | `fix/w00-g01-foundation-hardening` |
| Architecture documents | PR #21, kept separate |

## Decisions the reviewer and owner need to make

1. Accept or refuse the dated exception for Pillow (section 2).
2. Accept the new golden baselines, and decide what to do about three visual regressions they record (section 3).
3. Decide PR #20. The recommendation is to accept it with conditions (section 4).
4. Decide whether the owner's review bypass stays once a second reviewer is active (section 1).

## 1. Repository protection

Before this work every setting below was off and there were no branch rules. Each was read back from the GitHub API after it was applied.

| Setting | State on 24 December 2026 |
|---|---|
| Secret scanning | Enabled. No open alerts |
| Push protection | Enabled |
| Dependabot alerts | Enabled |
| Dependabot security updates | Enabled |
| Private vulnerability reporting | Enabled |
| Secret scanning for non-provider patterns, and validity checks | Disabled. Not part of this request |

Two rulesets cover `dev` and `main`.

| Rule | "Integrity" ruleset (30400716) | "Independent review" ruleset (30400718) |
|---|---|---|
| Who can bypass it | Nobody | Repository administrators, only from inside a pull request |
| Branch deletion and force-push | Blocked | |
| Changes arrive by pull request | Required | Required |
| `backend`, `mobile` and `goldens` pass, from GitHub Actions, on an up-to-date branch | Required | |
| Review conversations resolved | Required | Required |
| One approval, dismissed by new commits, not from the last person to push | | Required |

The repository has one administrator and one other collaborator with write access, who has not yet authored or reviewed a pull request. Without the bypass in the second ruleset, the owner could not merge anything if that person were unavailable. The bypass cannot skip CI, allow a direct push or allow a force-push. GitHub records each use. Remove it when a second reviewer is reliably available.

An administrator can still edit the rulesets themselves. GitHub offers no way to prevent that on a personal repository.

The rules were verified by reading them back. No force-push or deletion was attempted against `dev` or `main`.

## 2. Dependency advisories (D-09)

| Package | Advisory | Severity | When it applies | Fixed in | Action |
|---|---|---|---|---|---|
| pypdf 6.21.4 | [GHSA-vxwm-8m4v-3m2w](https://github.com/advisories/GHSA-vxwm-8m4v-3m2w), CVE-2026-150312 | High | A crafted character map in a PDF uses excessive memory when text is extracted. The project extracts text from PDFs | 7.2.0 | Upgraded to 7.2.0 |
| transformers 5.17.0 | [GHSA-p9cj-vqc4-6qf6](https://github.com/advisories/GHSA-p9cj-vqc4-6qf6), CVE-2026-145808 | High | The `serve` command lets a caller bypass its forced model. The project does not use that command | 5.25.0 | Upgraded to 5.25.0 |
| Pillow 13.0.0 | [GHSA-rr9w-vmjp-9cg9](https://github.com/advisories/GHSA-rr9w-vmjp-9cg9), CVE-2026-137940 | Moderate | Integer division in `ImageMath` can crash the process. Local, high complexity | Not released | Dated exception, below |

OSV lists no advisory for pypdf 7.2.0, transformers 5.25.0 or torch 2.14.0. The new transformers version also moves huggingface-hub to 2.8.0, tokenizers to 0.23.3 and hf-xet to 1.8.2, and adds httpx2, httpcore2, kernels, tomlkit and truststore to the machine-learning group. `uv.lock` pins all of them.

### Pillow

- Removal is not practical. Page cropping uses Pillow. The API imports it at run time, so it is now listed as a production dependency; before, an install without the development group could not read pages.
- A downgrade is worse. Pillow 12.3.0 has more than 40 published advisories.
- Nothing in the repository or its locked dependencies calls `ImageMath`. A test now fails if repository code starts to.
- The fix is merged upstream (pull request 10641) and due in 13.1.0 on 2 January 2027.

The exception is in `scripts/ci/osv-accepted.json`. It names one advisory, one package and one version, and expires on 16 January 2027. The CI check prints it on every run. It fails if the exception expires, if the locked version changes, or if the OSV record names a fixed version. OSV currently records only the last affected version, so a new Pillow release does not by itself fail the check. CI also runs only on pushes and pull requests. Someone has to look on 2 January 2027; Dependabot alerts and the expiry date are the backstop. Checked again on 24 December 2026: 13.0.0 is still the newest release. Any other advisory still fails the build. **This acceptance needs the owner's approval, which merging this pull request would give.**

### What the pypdf upgrade would have broken

pypdf 7 no longer ends extracted text with a newline. The API compares stored page text with a fresh extraction before it shows a page. In a database seeded with the old version, both demonstration pages returned 503 after the upgrade. `pdf_texts` in `services/api/sources.py` now normalises the ending, and a new test covers it. This keeps old pages valid only where the stored text ended in newlines. That holds for the demonstration book, the only one that takes this path. Any other stored page that differs is refused with a 503 and has to be imported again. The check itself is as strict as before.

pypdf 7 also removed `add_js`, which two tests used to build unsafe PDFs. They now build the same structure with `add_open_action`, and those PDFs are still rejected under both versions.

**Dependabot's PR #23 makes the pypdf change without this fix and should not be merged on its own.** PR #22 is also covered by this branch.

### Comparison of old and new versions

| Check | Result |
|---|---|
| pypdf, 173 local PDFs, 1,550 sampled pages | Page counts, labels and safety flags identical. Text differs on 3 pages, in whitespace only |
| Embeddings, 120 questions and 60 passages | Bit-identical |
| Reranker, 234 scores | Largest difference 0.0. No question crossed the relevance floor |
| Entailment model, 60 pairs | Identical |
| Claim checker set | Same in both: 12 of 14 true claims accepted, 1 of 14 false claims accepted |
| Retrieval evaluation, `holdout2` | 60 questions. Every answer, ranking and score identical; only timing and memory differ |

The question sets are existing ones that have been used before. They show that the upgrade changed nothing. They are not a new measure of accuracy.

## 3. Golden test failures (D-01)

284 of 285 golden tests failed on `dev`. Every changed image was rendered locally at the same commit and compared with its committed baseline.

| Cause | Images | Kind |
|---|---|---|
| Baselines rendered on a developer's Mac and checked on the CI runner, with no tolerance. PR #11 set up CI rendering, but the CI-rendered images were never committed | 145 of 285 match a local render pixel for pixel. All but one still fail on CI, because text smoothing differs there (at most 0.94% of pixels) | Platform rendering and CI configuration |
| Screens redesigned after the baselines were made: five-tab navigation, new hero cards, new answer layout | 139 of 285 | Stale baselines |
| The study planner read today's date, so its image changed daily | 1 of 285 | Test defect |

All 140 changed pairs were looked at before the baselines were replaced. `PlanScreen` now takes a clock that defaults to the current time, so the app behaves as before and the test uses a fixed date. The 284 new images come from the `golden-baselines` CI job (run 51524436009), on the same kind of runner that checks them. The comparison still has no tolerance.

![Before and after: two redesigned screens and one that differs only in text smoothing](evidence/g01/goldens-before-after.png)

### Visual regressions found

The review also found three real, minor regressions in the current app. They came with the redesign. They are recorded here and **not fixed**, because this task preserves the existing app. The new baselines contain them, so passing goldens do not mean these screens are right.

| # | Problem |
|---|---|
| VR-1 | The gap between the Practice and Profile headings and the card below has collapsed |
| VR-2 | At 390 px the full-screen button cuts the reader's title to a few letters |
| VR-3 | At 320 px with 200% text, tab labels break inside words ("Hom e"). This is an accessibility problem and should be fixed first |

![VR-1 and VR-2](evidence/g01/findings-headings.png)

![VR-3](evidence/g01/findings-tabs.png)

### Do the corrected tests detect defects?

Three small faults were put into a scratch copy, one at a time, and compared with an unmodified control.

| Change | Failed | Passed |
|---|---|---|
| None (control) | 0 | 285 |
| Action text colour, one step in one channel | 68 | 217 |
| One letter in the "Practice" heading | 19 | 266 |
| Corner radius from 20 to 21 | 10 | 275 |

## 4. PR #20 assessment

Head `b23ac27a349404c5a7f26b7ea9e9f74c538f4146`, merged locally onto this branch. It merged without conflicts.

**Recommendation: ACCEPT WITH CONDITIONS.** It has not been merged. That is the owner's decision.

| Area | Evidence |
|---|---|
| Single question embedding | 60 questions over a mix of shared and separate books: 120 embedding calls before, 60 after |
| Ranking | Same order for 60 of 60 questions on CPU, largest score difference 0.0. On MPS, 60 of 60, largest difference 0.0000012 |
| Device setting | `cpu` gives CPU, `mps` gives MPS, `auto` picks MPS on this machine. CPU and MPS embeddings gave the same top 20 for 120 of 120 questions, and none crossed the relevance floor |
| Search time, CPU | Two rounds. Median 418 and 565 ms before, 130 and 374 ms after. The machine was short of memory, so the direction is reliable and the sizes are not |
| Search time, MPS | Median 51 ms, one round |
| Fallback logging | Reason codes, counts, durations and error type names only. No question, passage or answer text |
| Model lifecycle | `keep_alive` for the local teacher model is read from the environment |
| Backend tests with this branch | 1,483 passed and 1 failed. The failure was a mistake in this branch's own new test, since fixed. The corrected file was run again with PR #20 merged: 49 passed |

The speed gain applies only when a question searches both the shared index and separately indexed books. The PR's author notes that all current official books are in the shared index, so students will not notice it today.

Conditions:

1. Merge it after this branch, and re-run CI on the updated head.
2. Keep `cpu` as the default. MPS was not tested under concurrent requests.
3. Remove machine-specific paths and tool names from its two showcase documents.
4. Do not quote its speed gain as a general improvement.

## 5. Architecture review preparation

ADRs 0009 to 0018 stay **Proposed**. PR #21 now has a review packet, `docs/adr/REVIEW-PACKET-0009-0018.md`, with the trade-offs, risks, feasibility evidence and open questions for each record. Preparing it turned up five problems to settle before acceptance, three of them in the authentication record (0011). PR #21 also records the owner's decisions of 24 December.

## 6. Test results

| Check | `dev` before | This branch |
|---|---|---|
| Backend tests, local | | 1,464 passed, 0 failed |
| Mobile analysis and tests without goldens, local | | No analysis issues. 671 passed, 4 skipped |
| CI `backend` | Failed at the advisory check. Tests: 1,454 passed, 1 skipped | Passed: 1,463 passed, 1 skipped. Advisory check passed with the Pillow exception listed |
| CI `mobile` | Passed | Passed |
| CI `goldens` | Failed, 284 of 285 | Passed |

The "before" column is run 51438182812, on the architecture branch, which has the same application code as `dev`. The last column is run 51526140525 on `9b375fb272fbaa3cd0fe7d656af8fd9f2f49f6b0`. Later commits change this report and one test's setup; their CI results are shown on the pull request.

The previous run, 51525877251 on `7e50b3e`, failed one backend test because the new stored-text test read the wrong field. `9b375fb` corrected it.

### An unreliable test

On commit `7dcaac8` the same code passed the pull request run (51528340681) and failed one backend test in the push run (51528329783). The test, `test_the_revision_lookup_checks_every_candidate_in_order`, is older than this branch. Its setup assumed that PostgreSQL returns an updated row last when no order is requested. That is not true when a vacuum has freed space earlier in the table. The product code was not at fault, because it does request an order.

In 5,000 trials on a table with the same history of rolled-back rows, the old setup failed 476 times and the corrected setup never failed. The test still fails when the original defect is put back. This matters more now that `backend` is a required check.

### A skipped test that hid a weakness

CI used to skip the photo question test because the runner had no suitable font. The runner now installs one, so the test runs. The first font tried, Liberation Sans, showed that reading an equation from a photo depends on the typeface. The same picture of `2x + 3 = 11` under a Bangla line was drawn in eight fonts and read on macOS. Five were read correctly: Arial, Times New Roman, Georgia, Verdana and DejaVu Serif. Three were not: Liberation Sans, DejaVu Sans and Inter. Liberation Sans failed in the same way on the Linux runner. The app asks the learner to check the recognised text before using it, which limits the harm. The CI test uses DejaVu Serif and proves that the Bangla and English readings are combined. It does not measure reading quality; that needs the evaluation set planned for W05.

### Commits

| Commit | Change |
|---|---|
| `3607032` | Fixed clock for the study planner |
| `77880bf` | pypdf 7.2.0 and transformers 5.25.0 |
| `9931add` | Dated Pillow exception and stricter check |
| `7e50b3e` | Golden baselines from the CI runner |
| `9b375fb` | Correction to the new stored-text test |
| `7dcaac8` | This report |
| The commit after it | Reliable setup for the revision lookup test |
| Later commits | Changes after the independent audit: Pillow as a production dependency, corrected notes, the photo test on CI |

## 7. Remaining risks and approvals

| Item | Who acts |
|---|---|
| Independent review of this branch and of ADRs 0009 to 0018 | A reviewer who did not write them |
| Pillow exception, until 13.1.0 is released | Owner approves. Upgrade before 16 January 2027 |
| VR-1, VR-2 and VR-3 | Owner decides when to fix them |
| Official textbook redistribution and derived practice | Needs NCTB permission. Stays disabled |
| The `goldens` check depends on GitHub's macOS image. A new image could change text smoothing and block merging | Render the baselines again with the CI job, and review them |
| Rulesets were read back but not attacked, and administrators can edit them | Owner reviews them when collaborators change |

Suggested order: this pull request, then PR #21, then PR #20. PRs #22 and #23 can be closed once this one merges. PR #24 holds only the first commit of this branch and is not needed.
