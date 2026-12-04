# Phase E-02 repository privacy report and history remediation proposal

**Nothing was pushed, merged, published, rewritten or rotated.** Values and identities are described here, never reproduced.

## 1. R5 evidence: original preserved, sanitised copy prepared

| Item | State |
|---|---|
| Original `docs/qa-01-r5/evidence/e3-records.json` | Unchanged in the repository. SHA-256 `e1b88340…0e` (full hash in `docs/qa-01-r5/evidence/sanitized/SANITIZATION.md`) |
| Private copy | Every R5 evidence file, byte-identical, with a `MANIFEST.sha256`, in an owner-only directory (mode 700, files 600) outside the repository. The location was given to the owner directly |
| Sanitised copy | `docs/qa-01-r5/evidence/sanitized/e3-records.json` (SHA-256 `d3a56bfe…7e`): exactly the 30 `cost_usd` fields removed, checked by equality. Tokens, models, IDs, verdicts, latencies, errors and citations are kept |
| Tool | `scripts/privacy/sanitize_evidence.py`: removes only monetary keys and never modifies its source |

## 2. Current tree scan (`feature/phase-e-02-runtime-integration`)

| Looked for | Result |
|---|---|
| Personal email addresses (gmail, yahoo, outlook, hotmail) | **None** in tracked files |
| Credentials: OpenAI and Google API keys, private keys, GitHub and Slack tokens | **None.** One fake test value that matched the pattern was renamed |
| Dollar amounts | **None** in docs, code, reports or the README |
| Monetary data fields | Only the original `e3-records.json` (30 real amounts). Synthetic values in `test_spending_authorization.py` are test inputs, not spend |
| Pinned instructor APK | No API key strings (see `docs/release/INSTRUCTOR-BUILDS.md` §3) |

## 3. History: what a new commit cannot fix

| Exposure | Where | Already on GitHub (`origin`, private)? |
|---|---|---|
| Personal email address as commit author | 210 author or committer entries across all local refs; 105 commits | **Yes**, 61 entries on `origin/dev` and `origin/main`; 44 more in unpushed local commits |
| Amounts in commit messages | 4 messages | **Yes**, all 4 are on `origin/dev` |
| Amounts in committed files | `a659b4a`, `c55c2f0` (later removed from the tree in `7b67dc0`) | **Yes**, on `origin/dev` |
| Amounts in committed files | `15663f3` (R5 `e3-records.json`) | No: local only |

The repository is private, which limits exposure but does not remove it: collaborators and clones keep the history.

## 4. Proposal for owner approval (not executed)

**Option A: leave history as is.** Use the sanitised file in any snapshot shared outside the owner. Accept that the 4 commit messages, 2 published commits and author email stay in the private repository's history. This is the lowest risk.

**Option B: rewrite history, then force-push.** This is destructive and changes every commit hash.

1. Make a full mirror backup: `git clone --mirror`, stored privately.
2. With `git filter-repo`:
   - use `--mailmap` to map the personal address to the GitHub no-reply address used by the other commits;
   - use `--replace-message` to redact the amounts in the 4 messages;
   - use `--replace-text` to redact `cost_usd` values and other amounts in blobs, or `--path` filtering to drop the original `e3-records.json` from history (keeping the sanitised file).
3. Re-run every test and the evidence verifier on the rewritten tip. Recompute every hash recorded in the QA and Phase E documents: freeze records and evidence hashes will change and must be re-documented.
4. Force-push only with the owner's explicit approval. Every collaborator must re-clone; open pull requests must be recreated.
5. Ask GitHub Support to purge cached views if the data is sensitive enough. Forks and clones cannot be recalled.

**Recommendation:** decide before the first push of the QA and Phase E branches. If Option A is chosen, push those branches with authorship fixed only for the 44 unpushed commits (a local rewrite of unpushed history), which needs the same approval but no force-push to existing remote branches.

## 5. Secret handling (unchanged decision)

The OpenAI key used in QA-01-R5 was shared in a chat session. The owner has chosen not to rotate it now. This phase did not read, retrieve, print or store it. Every live-mode path reads the key from the environment only and never logs it; the preflight prints neither the key nor any amount, which a test checks.
