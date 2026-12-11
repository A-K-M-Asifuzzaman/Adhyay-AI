# Release checklist: `dev` → `main` (v1.0.0, CSE 464 submission)

Tick each box only after it was actually done. Attach evidence links in the release PR.

## Code and tests

- [ ] `dev` CI is green on the release commit
- [ ] Locally: `flutter analyze` (no issues), `flutter test` (all pass; 3 opt-in live tests skipped), `uv run pytest -q` (all pass)
- [ ] Device journey on at least one emulator (`docs/demo/runbook.md`)
- [ ] Physical-device checklist completed (`docs/demo/physical-device-checklist.md`)

## Release artifact

- [ ] Signed APK built with the owner's key (`docs/release/signing.md`)
- [ ] `apksigner verify --print-certs` shows the owner's certificate, **not** `CN=Android Debug`
- [ ] SHA-256 recorded in the release notes
- [ ] Installed on a clean device and launched

## Documentation

- [ ] README: team table, roles, GitHub profiles, APK link, Figma View link
- [ ] Figma file shared (view link works in a private browser window)
- [ ] Final report PDF rebuilt (`python3 docs/report/build_report.py`) with every highlighted placeholder resolved
- [ ] Instructor clarifications answered and reflected in the compliance matrix

## Honesty

- [ ] No claim of NCTB content, live AI in the demo, physical-device tests or reviews that did not happen
- [ ] No secrets in the diff (`git diff main...dev --stat`, then review any config files)

## Merge

- [ ] PR `dev → main` approved by a teammate; merged with a merge commit (no squash, no force-push)
- [ ] Tag `v1.0.0`; GitHub Release with the signed APK attached
