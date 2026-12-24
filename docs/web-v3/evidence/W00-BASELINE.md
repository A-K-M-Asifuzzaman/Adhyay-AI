# W00 baseline evidence

All runs on 24 December 2026, on `dev` at `5ad28fb` (merge of PR #19), in a clean worktree. Host: Apple M3 Pro, 18 GB memory, macOS 27.3, Flutter 3.44.6, Python 3.12 (uv 0.11.14). Packages were installed from the local cache only (`uv sync --locked --offline`, `flutter pub get --offline --enforce-lockfile`). Nothing was downloaded.

## Test suites

| Check | Command | Result | Wall time |
|---|---|---|---|
| Backend unit, contract and PostgreSQL integration | `uv run pytest -q -rs` against a fresh disposable database `adhyay_w00_test` | **1,455 passed**, 0 failed, 0 skipped, 5 deprecation warnings | 5 min 51 s |
| Backend lint and format | `make check` scope: `ruff check services contracts`, `ruff format --check services contracts` | Pass | seconds |
| OpenAPI validity | `openapi-spec-validator` on `contracts/openapi.yaml` | Valid (OpenAPI 3.1.0, 65 operations, 174 schemas) | seconds |
| OpenAPI drift | `python -m contracts.build && git diff --exit-code contracts/openapi.yaml` | No drift | seconds |
| Mobile unit and widget (goldens excluded) | `flutter test --exclude-tags golden -j 4` | **671 passed**, 4 skipped, 0 failed | 1 min 10 s |
| Mobile static analysis | `flutter analyze` | No issues | 3 s |
| Mobile format | `dart format --set-exit-if-changed lib test integration_test` | 214 files, 0 changed | 1 s |
| Mobile golden tests | not run locally | See CI below | |

Golden baselines are rendered for the `macos-15` CI runner, and this host renders glyphs differently, so a local run would not test the baselines. The CI result is the reference.

## CI on the same commit

GitHub Actions run `49457607970` (push of `5ad28fb` to `dev`, 15 December 2026):

| Job | Result |
|---|---|
| backend | Success: 1,454 passed, 1 skipped |
| mobile | Success: 671 passed, 4 skipped |
| goldens | **Failure: 1 passed, 284 failed** |

The local backend run passed one more test than CI because the test CI skips runs on macOS. The golden failures predate W00. They are recorded in the [audit](../01-EXISTING-SYSTEM-AUDIT.md#known-defects) and scheduled for W01.

### CI on the W00 branch

GitHub Actions run `51438182812` (push of the W00 branch, 24 December 2026). The branch changes only files under `docs/`; `uv.lock` and `pubspec.lock` are identical to `5ad28fb`.

| Job | Result |
|---|---|
| backend | **Failure** at the OSV step. Lint and format passed; tests 1,454 passed, 1 skipped |
| mobile | Success |
| goldens | **Failure** (as on `dev`) |

The OSV step reported three advisories on locked Python packages that were not reported when `5ad28fb` was checked on 15 December:

| Package (locked) | Advisory | Severity | Published | Fixed in | Use in this code |
|---|---|---|---|---|---|
| pypdf 6.21.4 | GHSA-vxwm-8m4v-3m2w, excessive memory use through crafted CMap entries | High | 22 Dec 2026 | 7.2.0 | Parses approved local book PDFs only (`services/api/sources.py`, `services/ingestion/`); never student uploads |
| transformers 5.17.0 | GHSA-p9cj-vqc4-6qf6, model-pin bypass in the `serve` command | High | 6 Dec 2026 | 5.25.0 | The `serve` command is not used |
| pillow 13.0.0 | GHSA-rr9w-vmjp-9cg9, hardware exception from `ImageMath` integer division | Moderate | 22 Dec 2026 | No fixed release listed | `ImageMath` is not used |

Advisory details were read from the public OSV database on 24 December 2026. Exposure in the current code paths looks low, but `dev` will fail the same step on its next run. The upgrade is recorded as defect D-09 and is a W01 entry task, because it changes the lockfile and needs packages downloaded and the backend suite re-run.

## Multi-user load, model-free (F-02 run A, repeated)

`python -m scripts.eval.f02_load` with the hash embedder and the harness's 55 ms mocked tutor, one FastAPI process, in-process HTTP transport, a disposable PostgreSQL 16 cluster seeded only with the self-authored demonstration books. Raw output: [`load-model-free-5ad28fb.json`](load-model-free-5ad28fb.json).

| Learners | Other requests p50 | Turn p50 | Turn p95 | Queue wait p95 | Retrieval p95 | Unexpected statuses | Peak RSS | Peak DB connections |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 8 ms | 82 ms | 82 ms | 0 ms | 3 ms | 0 | 211 MB | 1 |
| 5 | 11 ms | 130 ms | 195 ms | 124 ms | 4 ms | 0 | 212 MB | 5 |
| 10 | 18 ms | 206 ms | 350 ms | 277 ms | 6 ms | 0 | 214 MB | 10 |
| 20 | 32 ms | 328 ms | 634 ms | 570 ms | 2 ms | 0 | 216 MB | 15 |

At every level each learner saw only their own progress, every answer cited the expected page, and every cross-account read of another learner's stream was denied. Twenty simultaneous paid-ledger reservations against a ceiling of two gave two accepted and eighteen refused, with no provider call.

These numbers match the F-02 report's run A within noise ([`docs/v2/f02/MULTI-USER-PERFORMANCE-REPORT.md`](../../v2/f02/MULTI-USER-PERFORMANCE-REPORT.md)). Turn latency is dominated by the admission queue (two active turns per process), not by retrieval.

**Not measured in W00:** the same harness with the real embedding and reranking models (F-02 runs B and C), because the `ml` dependency group is not installed on this host and installing it would need a download. Live generation latency was also not re-measured. Both are cited from their recorded sources in [12](../12-PERFORMANCE-AND-SCALABILITY.md#baseline).

## Web feasibility probes

| Question | Probe | Finding |
|---|---|---|
| Does the API accept browser cross-origin requests? | Read `services/api/app.py` | No CORS middleware. A browser on another origin cannot call the API. Same-origin routing is needed ([ADR 0010](../../adr/0010-same-origin-api-routing.md)) |
| Can a browser read the tutor event stream? | Read `tutor.py` `read_events` and the contract | `GET` with a Bearer header and `Last-Event-ID`. `EventSource` cannot send an `Authorization` header, so the web must read the stream with `fetch` and a streaming body parser |
| Is the stream incremental? | Read `tutor.py` `create_turn` | No. The answer is computed inside `POST .../turns` (202) and the events endpoint replays stored events ([ADR 0012](../../adr/0012-progressive-verified-tutor-streaming.md)) |
| Can a typed client be generated? | Contract inspection | 65 operations, all with `operationId`; 68 of the 174 component schemas contain a union (67 `anyOf`, one `oneOf` with a discriminator), and all but one only allow null; stream events typed through the `x-event-schema` extension with a discriminator on `event`. Generators ignore the extension, so the SSE reader is typed from the referenced component schemas ([ADR 0015](../../adr/0015-contract-first-typescript-client.md)). Running a generator needs a package download and is a W01 task |
| Can a browser fetch an official NCTB PDF directly, as the phone does? | One `OPTIONS` and one `GET` to the official distribution URL of one catalogue book, with `Origin: http://localhost:3000` | The preflight answers `Access-Control-Allow-Origin: *`, but the `GET` response carries no `Access-Control-Allow-Origin` header and ignores `Range`. A browser would block the read. The phone's download-and-verify flow cannot be copied into a web page ([ADR 0014](../../adr/0014-official-textbooks-on-the-web.md)). One observation on one date; NCTB's host may change |
| Do all operations require sign-in? | Contract inspection | Yes: all 65 operations use the `FirebaseBearer` scheme. Public pages cannot call the API without a new, explicitly public endpoint |

## Web framework spike

A throwaway build, run on 24 December 2026 outside the repository to test the budgets in ADR 0009 and the policy in ADR 0011. Nothing from it is kept in the product.

| Item | Value |
|---|---|
| Next.js | 16.5.3 with React 19.3.1, default settings, two routes with almost no content, `next build` |
| Comparison | Vite 8.4.6, React 19.3.1, React Router 8.5.5, one route |
| Size measured | Every script the page loads, compressed at the highest setting, without the legacy polyfill file (another 39 KB gzip that modern browsers skip) |

| Page | Brotli | gzip |
|---|---|---|
| Next.js, static page with one link | 119.6 KB | 139.9 KB |
| Next.js, client-rendered page | 116.8 KB | 136.8 KB |
| Vite with React Router | 84.4 KB | 97.3 KB |

| Policy sent with the client-rendered page | Inline scripts | Page became interactive |
|---|---|---|
| `script-src 'self'` | Blocked | No |
| `script-src 'self'` plus the SHA-256 of each inline script | Allowed | Yes, no violations |
| The same, plus `require-trusted-types-for 'script'` | Allowed | Yes, no violations |

One page in one browser (headless Chromium). Navigation between pages, other browsers, sign-in code and real content were not tested.

## Environment notes

- The local `adhyay_test` database was not marked disposable, so it was left untouched. The run used a new `adhyay_w00_test` database, marked and later dropped.
- The load test used its own temporary PostgreSQL cluster under `/private/tmp`, removed afterwards.
