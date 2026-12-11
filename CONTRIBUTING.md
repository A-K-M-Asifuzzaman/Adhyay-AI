# Contributing to Adhyay AI

## Branches

| Branch | Purpose |
|---|---|
| `main` | Released, reviewed code only. Changes arrive by pull request from `dev` |
| `dev` | Integration branch. Every change arrives by a reviewed pull request |
| `feature/<name>` | One screen, feature or task |
| `fix/<name>` | One bug fix |
| `docs/<name>` | Documentation only |

`main` and `dev` are protected:

- a pull request is required;
- at least **one approving review from another team member**;
- CI must pass;
- no force-pushes; history is never rewritten after publication.

## Setup

```sh
git clone https://github.com/A-K-M-Asifuzzaman/Adhyay-AI.git && cd Adhyay-AI
git config user.name  "Your Name"
git config user.email "<the email of your GitHub account>"   # commits link to your profile
uv sync --locked
cd apps/mobile && flutter pub get
```

Prerequisites and running the app: see the [README](README.md#getting-started).

## Workflow

```sh
git switch dev && git pull --ff-only
git switch -c feature/offline-search            # one branch per task

# … make the change, then run the checks CI runs …
make check && make test                         # backend: ruff, pytest
cd apps/mobile && dart format --set-exit-if-changed lib test integration_test \
  && flutter analyze && flutter test && cd ../..

git add <changed files>
git commit -m "feat(reader): search inside a downloaded book"
git push -u origin feature/offline-search
gh pr create --base dev --fill
```

**Commit messages** follow [Conventional Commits](https://www.conventionalcommits.org/):

- `feat:`, `fix:`, `docs:`, `style:`, `test:`, `refactor:`, `perf:`, `build:`, `ci:`, `chore:`;
- an optional scope, for example `fix(tutor): …`;
- the imperative mood.

**Keep commits meaningful:** one logical change per commit, with tests where the logic changes.

## Pull requests

The [template](.github/pull_request_template.md) asks for:

- what changed and why;
- how it was verified, with test counts and the device used;
- screenshots for UI changes.

**Reviewers:**

1. Read the diff and the description.
2. Check out the branch with `gh pr checkout <n>` and run the checks, or confirm CI is green.
3. Try the change on an emulator or device when it affects the UI.
4. Leave at least one substantive comment or question, then approve with `gh pr review <n> --approve`.

**Merging:** after approval and green CI, merge with **"Create a merge commit"** so history is preserved, then delete the branch.

## Open tasks

| Task | Branch | Done when |
|---|---|---|
| Figma prototype from the [design package](docs/design/figma/FIGMA-DELIVERY-CHECKLIST.md) | — | View link added to the README |
| Physical-device acceptance run, including a real camera capture | `docs/physical-device-results` | [Checklist](docs/demo/physical-device-checklist.md) filled with results |
| Signed release APK | `release/v1.0.0` | Signature verified as in [signing](docs/release/signing.md); APK attached to the GitHub Release |
| Make the journey test's "From 2 pages" assertion independent of the retriever setting | `fix/journey-test-retriever` | Passes against both retrievers |
| Google Sign-In (recommended by the course) | `feature/google-sign-in` | Works with a Firebase project; tests added |
| Upgrade `firebase_auth` / `firebase_core` past the Kotlin Gradle Plugin warning | `chore/firebase-kgp` | Warning gone; all tests and the device journey pass |
| Teacher-reviewed terminology overlay | `data/teacher-terminology` | Approved rows in `services/api/fixtures/terminology-audit.json`, each with reviewer and date |

## Releasing (`dev` → `main`)

Follow the [release checklist](docs/release/checklist.md). Then:

```sh
gh pr create --base main --head dev --title "Release v1.0.0"
# after a teammate approves and CI is green, merge, then:
git switch main && git pull --ff-only
git tag -a v1.0.0 -m "Adhyay v1.0.0"
git push origin v1.0.0
gh release create v1.0.0 adhyay-v1.0.0-2-release-signed.apk --title "Adhyay v1.0.0" --generate-notes
```

## Security

- Never commit `.env`, `android/key.properties`, keystores (`*.jks`, `*.keystore`) or service credentials. All are git-ignored.
- Report a vulnerability privately to the maintainers rather than in a public issue.
