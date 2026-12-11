# Remaining release gates after QA-01-R1

None of these can be closed inside R1's restrictions: no pushes, no production Firebase, no paid calls, no NCTB work, no OS services without approval.

| Gate | Finding | Needs | Owner |
|---|---|---|---|
| Independent recheck of R1 | all | A reviewer other than the implementer | Reviewer |
| Remote CI run | L05 | A push of the branch (not authorised) so the hardened workflow, including the macOS golden job, runs on GitHub | Owner |
| Production identity and deployment | M01 | A real Firebase project, service configuration and trusted HTTPS hosting | Owner |
| Rights for real content | M01 | Recorded grants. Under default deny, production serves nothing without them. | Owner, rights holder |
| Generative tutoring | M02, M01 | An approved tutor provider and spending approval. The rule-based validator is not semantic entailment, so held-out evaluation on real content is needed before enabling it. | Owner |
| Demo supervision across a mass kill | L09 | Approval to install the LaunchAgent (steps in `DEMO-OPERATIONAL-RELIABILITY.md`) | Owner |
| Android demo device | L09 recurrence | Start an emulator and install `builds/Adhyay-demo-debug.apk` (four `adb` commands in `DEMO-GUIDE.md`) | Owner |
| Physical-device checks | L08, H2, H4 | Status bar and keyboard on a real iPhone and Android phone; app-switcher snapshot on Android 12 or older | Owner, team |
| Startup retry with real plugins | H1 | Fault injection after native Firebase initialisation | Next QA phase |
| Native full journey on the R1 build | final verification | An authenticated iOS and Android journey against a database that matches the journey's content expectations | Next QA phase |
| Performance on devices | I05 | Profile-mode runs (QA-02) | Next QA phase |
| Instructor runtime dependency refresh | H01 residual | The pinned runtime still locks certifi 2026.7.22. It makes no outbound TLS calls, so the risk is low; refresh it at the next package rebuild. | Owner |
