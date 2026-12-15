# S01 handoff: showcase hardening, 15 December 2026

For the final acceptance session. The showcase is at 1:30 PM (Asia/Dhaka).

**State: conditional go.** The code is tested and pushed. The speed targets are **not met on this Mac as it is now**,
because it is swapping heavily. They can only be judged after a clean reboot.

## 1. Commits and branches

| Item | Value |
|---|---|
| Baseline (rollback) | `d8a115352fa3ca9923e9c4d3ab4eb3e6615b5f80`, local tag `s01-baseline-d8a1153`, remote `improve/phase-02-intelligence` |
| Hardening branch | `showcase/s01-hardening`, pushed to `origin`; pull request #20 into `dev`, not merged |
| Last code commit | `d8b1e672269b91dd20f953d7c6b4ef7f86f3488d` (only this document comes after it) |
| `feature/instructor-mandatory-completion` | Fast-forwarded from `06f74c1` to `d8a1153` (no commits of its own, no force) |

| Commit | Change |
|---|---|
| `e8ac202` | One question embedding when the shared and fallback indexes are both searched |
| `44ef72c` | A page read no longer shortens the AI Teacher model's stay in memory |
| `067876e` | Fallback reasons are logged as codes, counts and times |
| `d8b1e67` | `ADHYAY_LOCAL_EMBEDDING_DEVICE=cpu\|mps\|auto`, default `cpu` |

Files: `services/api/{app,corpus_retrieval,generative_teacher,multilingual_index,settings,vision_exercise}.py`, and
`services/api/tests/{test_corpus_index,test_embedding_device,test_flagship_reasoning,test_generative_teacher}.py`.
Nothing under `apps/mobile/` or `contracts/` changed. Between the APK's commit `d8aa410` and the baseline, `apps/mobile`
differs only in two code comments.

## 2. Tests run on `d8b1e67`'s code

```sh
export PGHOST="$HOME/Library/Application Support/Adhyay/v2-f02" PGPORT=55480
export ADHYAY_TEST_DATABASE_URL=postgresql+psycopg:///adhyay_p2_test     # disposable
V="$HOME/Library/Application Support/Adhyay/venvs/v2-f02-ml/bin"
"$V/python" -m pytest -q -rs          # 1475 passed, 0 failed, 0 skipped (326 s)
"$V/ruff" check services              # clean
"$V/ruff" format --check services     # clean
```

- The focused files named in the S01 brief, plus the F-02 and device tests: 275 passed.
- `ruff check .` reports 40 older findings in `docs/qa-01*` evidence scripts. The baseline reports the same 40.
- Claim check (`scripts.eval.flagship.claims_check`, self-authored items): 12 of 14 true claims accepted, **1 of 14 false
  claims accepted**, the same as before. No threshold changed.
- Flutter tests were not run, because nothing in the app changed.

## 3. The duplicate embedding: fixed, but not the showcase bottleneck

The new test counts question embeddings for mixed, all-shared and all-fallback scopes, and compares order and scores with
exact cosine values. With the vector reuse removed, it fails because the question is embedded twice. A supplied vector of
the wrong size or with a non-finite value is refused, and so are two indexes with different embedding identities.

**It does not speed up any current book.** All 65,116 passages of the 160 official books are in the shared index, none
missing, so official books never search the fallback. Demonstration books use only the fallback. The double embedding
needs an official passage that is missing from the index.

## 4. Measured speed, before the reboot

18 GB Mac, 35 days up, about 45 GB of swap in use. Seconds per whole turn, one question at a time:

| Question | `d8a1153` | S01, CPU (two runs) |
|---|---|---|
| What is velocity? | 20.2 | 23.0, 22.5 |
| What is an atom? | 27.3 | 13.0, 8.0 |
| কোষ কী? | 42.5 | 31.8, 28.5 |
| What is a computer network? | 33.2 | 39.6, 44.6 |
| ত্বরণ কাকে বলে? | 45.8 (504) | 43.9, 46.5 (504) |

These differences are noise from swapping, not an improvement or a regression.

A profiled run on the real request path shows where the time goes. Keyword index, tokenising and filters take under
0.2 s each. Every model call is slow: embedding **one** question took 0.9 to 17 s on CPU and 2.6 to 16 s on MPS. The N-01B
note in `multilingual_index.py` records about 31 ms on the Apple GPU. Model weights are being read back from swap on
each turn. No code change here fixes that; freeing memory does.

Memory seen at the time (footprint): API 8311 8.2 GB, Docker VM 7.6 GB, API 8303 7.1 GB, API 8301 6.9 GB, and a
22-day-old `experiments.vlm` process 4.4 GB. None was stopped.

## 5. Embedding device

The launcher needs no edit, because it passes the caller's environment on.

```sh
cd ~/Adhyay-Codex-Delivery
ADHYAY_LOCAL_EMBEDDING_DEVICE=mps nohup zsh start-candidate.zsh > api-8311-mps.log 2>&1 &   # experiment
nohup zsh start-candidate.zsh > api-8311.log 2>&1 &                                         # CPU (default)
```

- The device is chosen once at start-up and never changes while running. `mps` without an Apple GPU refuses to start.
  `auto` uses CPU there.
- The embedder takes the existing process-wide GPU lock, for loading as well as running.
- To recover from any Metal error: stop 8311, then start it without the variable.
- So far: five consecutive questions ran on MPS without a Metal error or a crash. That used a profiling copy of the
  server whose own bug turned four answers into 503 after the models had finished. The fifth was a 504 in 1.6 s, probably
  the database's 1.5 s statement limit. This is **not** acceptance, and MPS was not clearly faster. Use CPU unless the
  clean-host run says otherwise.

## 6. Reading the fallback log

```sh
grep '"fallback"' ~/Adhyay-Codex-Delivery/api-8311*.log
```

Reasons: `verification`, `timeout`, `model_unavailable`, `bad_reply`, `model_not_found`. Only named counts, the time and
an error type name are written. Today the visible cause of most fallbacks was `bad_cite` (the model cited a passage number
that was not given) or `unsupported`. The learner then gets the textbook's own words, as designed.

## 7. Before the reboot

1. **Test accounts live only in the Auth emulator's memory.** They are saved in
   `~/Adhyay-Codex-Delivery/auth-export-2026-12-15` (200 accounts, owner-readable, outside Git). An import into a
   separate emulator gave identical accounts, and the demonstration account signed in. Accounts made after 11:37 AM are
   not in it.
   `firebase emulators:export` fails on the running emulator, because its working folder no longer exists.
2. Ask the owner to save open work (PowerPoint, Cursor, browsers).
3. Stop this PostgreSQL cleanly:
   ```sh
   D="$HOME/Library/Application Support/Adhyay/v2-f02"
   /opt/homebrew/opt/postgresql@16/bin/pg_ctl -D "$D/pg" stop -m fast
   ```
4. The owner reboots. Afterwards open only what the showcase needs.

## 8. Cold start, in this order

```sh
# 1. PostgreSQL (55480, socket only)
D="$HOME/Library/Application Support/Adhyay/v2-f02"
/opt/homebrew/opt/postgresql@16/bin/pg_ctl -D "$D/pg" -l "$D/pg-s01.log" \
  -o "-c listen_addresses= -k '$D' -p 55480" start
/opt/homebrew/opt/postgresql@16/bin/pg_isready -h "$D" -p 55480

# 2. Qdrant (6333): open Docker Desktop; the container adhyay-qdrant restarts by itself
curl -fsS http://127.0.0.1:6333/readyz
curl -s http://127.0.0.1:6333/collections/n01-corpus-ccc82a76d4030aee2d9f8ed88f99946b | grep -o '"points_count":[0-9]*'   # 65116

# 3. Auth emulator (9099), WITH the saved accounts
cd ~/Adhyay-Codex-Delivery/Adhyay-AI
nohup firebase emulators:start --only auth --project demo-adhyay-local --config firebase.json \
  --import "$HOME/Adhyay-Codex-Delivery/auth-export-2026-12-15" > ../auth-9099.log 2>&1 &

# 4. Ollama (11435)
cd ~/Adhyay-Codex-Delivery
OLLAMA_HOST=127.0.0.1:11435 OLLAMA_MODELS="$HOME/Adhyay-Codex-Delivery/ollama-models" \
  OLLAMA_MAX_LOADED_MODELS=1 OLLAMA_NUM_PARALLEL=1 \
  nohup /Applications/Ollama.app/Contents/Resources/ollama serve > ollama-11435.log 2>&1 &

# 5. API (8311). It took 16 s to become ready today.
nohup zsh start-candidate.zsh > api-8311.log 2>&1 &
curl -s http://127.0.0.1:8311/ready
```

The PostgreSQL command is built from the running server's own options; it has not been run, because the server was left up.

- Start the Auth emulator **before** `2-Restore-if-down.command`. That script starts an empty emulator when 9099 is free.
- Keep the 8303 fallback ready but **stopped** unless it is needed: it loads its own copy of the models. Its script needs
  the external SSD `ssd(mac)2`. Do not start 8000 or 8301.
- Ask one question in each language before the audience arrives, so that the models are loaded.

Restart only the API:

```sh
pkill -f "uvicorn services.api.app:create_app --factory --host 127.0.0.1 --port 8311"
cd ~/Adhyay-Codex-Delivery && nohup zsh start-candidate.zsh > api-8311.log 2>&1 &
```

## 9. Physical Android phone

```sh
export PATH=/opt/homebrew/share/android-commandlinetools/platform-tools:$PATH
shasum -a 256 ~/Adhyay-Codex-Delivery/adhyay-flagship-arm64-release-TESTSIGNED-d8aa410.apk
# c49b7ce3a2463383e948e8db981cbce4dcc1ee198c0e7b96f9c3a7e0a518625b   (verified 15 December, 11:33 AM)
adb devices                              # accept the USB debugging prompt on the phone
adb reverse tcp:9099 tcp:9099
adb reverse tcp:8311 tcp:8311
adb install -r ~/Adhyay-Codex-Delivery/adhyay-flagship-arm64-release-TESTSIGNED-d8aa410.apk
```

Both `adb reverse` lines are lost when the cable is pulled or the phone restarts; run them again. The phone needs the USB
cable for the AI Teacher. A downloaded book opens without it.

## 10. Rollback

```sh
pkill -f "uvicorn services.api.app:create_app --factory --host 127.0.0.1 --port 8311"
cd ~/Adhyay-Codex-Delivery/Adhyay-AI && git switch improve/phase-02-intelligence   # d8a1153
cd .. && nohup zsh start-candidate.zsh > api-8311.log 2>&1 &
```

There is no migration or data change to undo.

## 11. Acceptance targets (S01 measurements, before the reboot)

| Target | Now |
|---|---|
| Warm demonstration explanation under 10 s | Not met: 41.7, 44.7 and 25.4 s, swapping (two generated, one textbook words) |
| Warm official Bangla explanation under 15 s | Not met: 28 to 46 s, swapping |
| Warm official English grounded answer under 15 s | Not met reliably: 8 to 45 s, swapping |
| Warm retrieval under 5 s | Not met reliably: 1.3 to 27 s, swapping |
| Five consecutive turns without an MPS or backend crash | CPU: no crash, one 504. MPS: see section 5 |
| Standalone maths solve under 500 ms | Met when warm: 30, 210 and 10 ms. The first call took 598 ms |
| No regression in citations or verification | Test suite and claim check agree with the baseline |
| Physical phone, offline reading, reconnect | Not tested in S01 |
| APK checksum unchanged | Confirmed |

If MPS fails any of these, use CPU. If this branch fails an essential check, go back to `d8a1153`. If turns still take
over 15 s after the reboot, look at `sysctl vm.swapusage` first.

## 12. Remaining risks

- A turn near 45 s ends in a retryable 504. This happened on ত্বরণ কাকে বলে? with both the old and the new code.
- Most sampled answers were the textbook's own words, not a generated explanation. Do not promise a generated one.
- The longer model stay after a page read is tested on the outgoing request, not observed on the live model.
- Page reading was tested on one maths page only.
- The showcase runs on this Mac with a local Auth emulator. It is not a deployed service.
