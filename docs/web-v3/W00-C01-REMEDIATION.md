# W00-C01: remediation after the independent audit

An independent audit (W00-R01) reviewed pull requests #25, #21 and #20 on 24 December 2026. This report lists what was corrected, how each correction was checked, and what still needs a decision. Nothing has been merged or deployed, and W01 has not started.

The audit also raised one security matter. It is handled separately and reported to the owner privately, so it is not described here.

## Where the corrections are

| Work | Pull request | Audited at | Now at |
|---|---|---|---|
| Dependencies, golden baselines, repository protection | #25 | `56ac97a` | `fda0a54` |
| Architecture documents and ADRs 0009 to 0018 | #21 | `07f8205` | `4c49261` |
| Layout defects VR-1 to VR-3, and this report | On top of #25 | New | See the pull request |
| Retrieval and logging changes from the showcase | #20 | `b23ac27` | `46f5103` |

The audit's results apply to the commits in the third column. The later commits need a closure review.

## Architecture records (#21)

All ten records stay **Proposed**.

| Finding | Correction |
|---|---|
| H-2: textbook rights were described as "grants only" | Document 14 has a table of what the code allows and denies, including server-side processing, page display and offline text from official books without a grant. ADR 0014 allows only the official-link path to be built now |
| M-1: the proxy rules would have broken the Flutter app and SMS callbacks | ADR 0010 routes `/v1/`, `/health` and `/applink/` to the API, and says which forwarding header is trusted from where |
| M-2: nonces and static pages exclude each other | ADR 0011 uses script hashes. On a throwaway Next.js build in Chromium, the page did not start with a plain strict policy and started without violations once the hashes were added |
| M-3: streaming would have needed a contract change, and a crash left a turn running for ever | ADR 0012 keeps the three existing stages, adds leases, a sweep and recovery tests, and sends something at least every 10 seconds |
| M-4: MFA, App Check and revocation | ADR 0011: the API checks the second factor itself, App Check is left out of 3.0, and the revocation check has a limit to be measured in W02 |
| M-5: consent could open conversations to teachers | ADR 0013 and every document that mentions teacher access follow the owner's decision: conversations are private, teachers see aggregates only |
| M-6: inference service and container image | ADR 0017 adds authentication, logging rules and an exact address allowlist. Pillow is now a production dependency (#25) |
| ADR 0009: no budgets or fallback rule | Budgets with numbers, and three triggers for moving to Vite. The old 100 KB budget for public pages was impossible: an empty page is 120 KB |
| ADR 0016: deletion could wait behind a long job | Account deletion has its own worker |
| L-4: wrong statements about the contract and the test count | Corrected in ADR 0015, document 06 and the baseline. The design in ADR 0015 is unchanged |

M-7 (no human review yet) cannot be closed by a document change.

## Foundation (#25)

| Finding | Correction |
|---|---|
| L-1: a comment promised too much about old page text | Narrowed: only stored text that ended in newlines stays valid; anything else is refused |
| L-2: the Pillow exception was described as noticing any new release | Corrected. The check fails only when the advisory record names a fixed version, the version changes, or the date passes |
| L-5: CI skipped the photo question test | The runner now installs a font and runs it. This showed that equations in some typefaces are misread; see the hardening report |
| Pillow exception | Still one advisory and one version, expiring on 16 January 2027. 13.0.0 was still the newest release on 24 December |

## Layout defects

![The three fixes, before and after](evidence/c01/fixes-before-after.png)

| Defect | Cause | Fix |
|---|---|---|
| VR-3: tab names broke inside words | Five tabs do not have room for the words at large text sizes. It also happened at 130% on a 320 px screen and at 200% on a 390 px screen | All five labels use the largest size at which every word fits, never larger than the system setting. A long press shows the name at the full system size, and screen readers are unaffected |
| VR-2: the reader title was cut to a few letters | Five or six buttons in the bar | On phones, reading appearance, original page and focus mode move into a menu, and the title may use two lines. Wide screens are unchanged |
| VR-1: no gap under the Practice and Profile headings | The spacing was lost in the redesign | The same gap the Learn screen has |

![Large text on narrow screens, before and after](evidence/c01/fixes-large-text.png)

- 23 new tests measure these layouts with the real fonts, in both languages, at three widths and three text sizes. 12 of them fail on the old code. They also check the size and names of the buttons in the reader's new menu.
- 44 of 285 golden images changed. The same 44 changed on this Mac and on the CI runner, and each shows one of the three fixes. The other 241 are identical. The committed images come from CI run 51548886365.
- One trade-off: at 320 px and 200% text, tab labels are drawn at about 125%, because larger words do not fit.
- Seen but not fixed: in the reader at 320 px and 200% text, a very long Bangla word in a section heading (সালোকসংশ্লেষণ) still breaks.

## PR #20

- The two showcase-day documents are gone. A short engineering note replaces them and says plainly that the change does not speed up any current book.
- `cpu` stays the default device.
- L-3 is fixed: a page read now keeps the AI Teacher's model loaded when that model is the default one.

It stays separate and needs the owner's approval.

## Verification

Run locally on 24 December 2026.

| Check | Tree | Result |
|---|---|---|
| `pytest -q -rs`, split into four parallel parts, each with its own database | #25 | 1,464 passed, 0 failed |
| The same | All open branches merged in the order below | 1,500 passed, 0 failed |
| `flutter test --exclude-tags golden` | Layout branch, and the merged tree | 694 passed, 4 skipped, on both |
| `flutter test --tags golden --update-goldens`, before and after | #25 and the layout branch | 285 rendered; 44 differ |
| `flutter analyze`, `dart format --set-exit-if-changed`, `flutter gen-l10n` drift | Merged tree | Clean |
| `ruff check` and `ruff format --check` on `services contracts` | Merged tree | Clean |
| `python -m contracts.build` with `git diff --exit-code`, and `openapi_spec_validator` | Merged tree | No drift, valid |
| `python scripts/ci/osv_check.py uv.lock apps/mobile/pubspec.lock` | Merged tree | 237 packages; only the accepted Pillow advisory |
| Relative links in the documentation | #21 and the merged tree | None broken |

GitHub's results are on each pull request. #21 and #20 stay red until #25 is in `dev` and they are updated from it.

Not done: no run on a phone or simulator, no live model, no browser test of the web design beyond the single page above.

## What people still have to decide

| Decision | Who | Needed for |
|---|---|---|
| Approve the Pillow exception by merging #25 | Owner | W01 |
| Closure review of the corrected commits | Independent reviewer | W01 |
| Accept or reject ADRs 0009, 0010, 0015 and the content security policy part of 0011 | A person who did not write them, and the owner | W01 |
| Decide PR #20 | Owner | W01 |
| Whether the learner-copy basis may stay in use, and whether offline text under it is redistribution | Owner, with legal advice | Any public release |
| Identity Platform upgrade for staff MFA, and sign-in methods | Owner | W02 |
| Whether teachers may see one student's results on assigned work | Owner | W08 |

## Merge order

1. #25
2. The layout fixes
3. #21, after an update from `dev`
4. #20, only if the owner approves it

Close #22, #23 and #24 after #25: their changes are already in it. Each merge needs green checks on an up-to-date branch.

## W01 readiness

**Not ready yet.** The corrections W01 depends on are written and tested, but nothing is merged and no person has accepted the records. W01 can start when the four W01 rows above are done.
