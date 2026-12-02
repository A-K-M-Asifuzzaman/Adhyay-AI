# Phase UI-06-R3 device performance

**PHASE_UI_06_R3_BLOCKED**

ADB detected no physical Android device before the simulator launch. A second inventory showed only the audit Android emulator, the iOS simulator and the Mac. The Nothing Phone (3a) Pro was unavailable for USB profiling. The phase collected no new simulator timing samples.

The private publish checkout was clean on `feature/ui-06-r2-performance-closure` at `8e6586191f9b76d96caee0f2eee73bbfafc43c7d`. Security baseline `1f13365` was an ancestor. The requested local branch is `feature/ui-06-r3-device-performance`. Production Flutter and backend code, dependency locks, the Riverpod and download regressions, and the R2 fixed-order fixture carry forward. No earlier branch moved.

The existing instructor startup script seeded and launched a separate PostgreSQL database and matching content-addressed blob store. Its readiness endpoint returned ready with migrations current. Separate Firebase Auth configuration and loopback ports keep the demo outside the R2 benchmark services. The original `adhyay_demo` database was left in place. English and Bangla catalogue and full PDF downloads passed authenticated smoke checks. Both debug simulator builds started against this demo and were left running for manual testing. [Launch instructions and QA](DEVICE-QA-REPORT.md)

The R2 verification baseline remains 657 Flutter passes, 189 golden comparisons, 291 focused checks, 33 Practice checks, 13 standalone regressions, 615 backend passes and four isolated live checks. R3 changed demo tooling only. Those baseline suites remain credited to R2. [Regression evidence](../ui-06-r2/REGRESSION-VERIFICATION.md)

The next useful measurement is the fixed-order profile comparison of exact UI-05 and UI-06-R2 on the authorized phone. Record active refresh and thermal state, and use that device evidence to decide whether an optimization is warranted. [Benchmark status and protocol](PHYSICAL-BENCHMARK-RESULTS.md)

All repository work was local. External paid API spend and Meshy use were zero.
