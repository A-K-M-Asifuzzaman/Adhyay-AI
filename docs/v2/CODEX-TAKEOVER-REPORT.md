# Codex takeover report

4 December 2026

## Repository and recovered work

The authoritative checkout is `/Volumes/ssd(mac)2/Adhyay-Workspace/Adhyay-AI-publish` and its current branch remains `feature/ui-07-final-quality-assurance` at `f362a8c2cf36aa2f037136608a461a6c28a398cf`. I checked the registered worktrees and local branches, tags, commit history and stash list. The Phase E-03 worktree and release tag agree on RC3. No existing local v2 branch, F-01 worktree or unfinished F-01 changes were found in the authoritative repository. The RC3 branch is the inherited implementation, including Claude's earlier corpus mapping and R5 evidence. I reused those artifacts and did not copy anything from the obsolete checkout.

The new branch `feature/adhyay-ai-v2-nctb-learning-platform` lives in `/Volumes/ssd(mac)2/Adhaya AI/Adhyay-AI-v2`. RC1, RC2 and RC3 still point to `09be07334a323aca26ec9628c918d1d1f5050e8d`, `972aeb8fb731e6d44e49c163d9ec47e5b40b24bf` and `7f1dcaea52e78a1aea96aece5f91e55a3111523f` respectively. No remote action was made.

## Local implementation checkpoints

| Checkpoint | Commit |
| --- | --- |
| RC3 independent review | `e1b426f06ab420956f7bc2bb704f0c6b0479f79f` |
| F-01 implementation and registry | `6640350f21880ab0cac84beec1bb772e31fabc34` |

## Decisions

- **RC3** passed independent offline review for the self-authored extractive academic demo. Reproduced 100 focused backend tests, 920 saved verifier decisions and all 61 offline evidence checks. Verified 200 release checksums and the signed academic APK identity. The original instructor backend remained healthy on its pinned internal runtime. [Independent RC3 review](RC3-INDEPENDENT-REVIEW.md).
- **Phase F-01** implements a backend-backed, rights-aware library, exact edition and revision selection, page search, bookmarks and highlights, and chapter/page/selection entry into the teacher. It reuses original PDF reading, offline assets, reading progress and history. [F-01 implementation report](PHASE-F01-IMPLEMENTATION-REPORT.md).
- **NCTB** has 162 local 2026 General Secondary files covering all 198 official rows for that stream, with 24,629 pages and 90,044 prepared chunks. The 70 Dakhil and 123 technical listings have no local copy in this inventory. No license or acceptance was inferred from files, OCR flags or an instructor request. [Coverage report](NCTB-CORPUS-COVERAGE-REPORT.md) · [Registry](nctb-coverage-2026.json) · [Permission matrix](NCTB-PERMISSION-MATRIX.md).
- **F-02** is ready for a zero-spend authorized pilot. The hash baseline's sky-color false match was reproduced on self-authored Science content. The paid path awaits a bounded experiment proposal and explicit spending approval. Official OpenAI embeddings and Responses API remain the selected external providers. [Retrieval upgrade plan](RETRIEVAL-UPGRADE-PLAN.md) · [Educational evaluation protocol](EDUCATIONAL-EVALUATION-PROTOCOL.md).

## Engineering handoff

The next task is a small offline multilingual comparison on reviewed, authorized content. Pin the baseline, test the sky-color negative and quantify the quality and latency trade-off on the development set before touching a fresh teacher-reviewed holdout. In parallel, the owner or supervisor needs written approval for a small exact-edition textbook pilot. The [master specification](MASTER-FUNCTIONALITY-SPECIFICATION.md), [implementation gap audit](CURRENT-IMPLEMENTATION-GAP-AUDIT.md) and [engine architecture](AI-ML-ENGINE-ARCHITECTURE.md) place the later photo, symbolic reasoning, assessment, adaptive planning, revision and lab features behind those evidence-driven milestones.

Current ownership and constraints are in the [progress checkpoint](PROGRESS-CHECKPOINT.md).
