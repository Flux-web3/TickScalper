# Project-owner evidence

## Current status — 20 November 2026

- **E0 unarmed Tickmill-Demo identity preflight:** PASS for EURUSD and XAUUSD. Both runs report `READY_UNARMED` / `NOT_ARMED_NO_TRADE` and zero order/deal/position tickets. This is not an order-lifecycle pass.
- **Latest CI build:** [run 44665949406](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406), [artifact 14597014438](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406/artifacts/14597014438); E0/E1-E2/candidate probes compiled at 0 errors / 0 warnings.
- The exact EX5 hash/source commit used in the owner's attachment is missing; binary provenance remains unverified.
- E0 negative tests, paired BUY/SELL lifecycle, E1/E2 terminal runtime and STR-01 synthetic probe execution remain NOT RUN.
- The 20 Nov Journal copy is redacted. An account-identifying screenshot was excluded.

See the [E0 evidence review](TICKSCALPER%20DEMO%20PREFLIGHT/runtime-execution-e0/README.md).



Keep project-owner platform results separate from community tester runs.

- `compilation/` — v0.4.1 evidence: screenshots 255–257 show all three MetaEditor compilations with **0 errors, 0 warnings**; `20261116.log` confirms **170 native assertions passed, 0 failed**; [Screenshot 261](compilation/Screenshot%20(261).png) shows all three full SHA-256 values, also stored in [STR1-v0.4.1-SHA256.txt](compilation/STR1-v0.4.1-SHA256.txt).
- `native-tests/` — evidence index for the v0.4.1 synthetic test execution; the complete Experts log is in `compilation/20261116.log`.
- `runtime-smoke-test/TickScalper/STR1_v0.3.0/` — historical v0.3.0 evidence only: three compile screenshots, one 43/0 native-test screenshot, two Exness DEMO runs and four rejected setup-attempt event files. Do not treat it as v0.4.1 evidence.

## Current v0.4.1 evidence status — 16 November 2026

- MetaEditor: all three v0.4.1 source files show **0 errors, 0 warnings** in screenshots 255–257.
- Native MT5 tests: full Experts log confirms **170 PASS, 0 FAIL**, with `passed=170 failed=0` and `STR1 NATIVE TESTS: ALL PASSED`.
- SHA-256: three 64-character hashes are recorded in `compilation/STR1-v0.4.1-SHA256.txt` and shown in screenshot 261.
- Additional provenance: full compiler transcripts and MetaEditor/compiler build number have not yet been supplied. The EX5 binaries are not stored in this evidence folder; preserve the exact binaries associated with the recorded hashes.

The compile, native-test and hash-capture checks are screenshot/log-backed PASS. The hashes are associated with intended source commit `1eaf63e0bf47e73e53c6a979626c7ea71fee5d51`, but the screenshots do not independently prove the exact Git commit used at compile time. Do not claim a cryptographically verified source-to-binary build. This evidence does not grant tester permission; the owner must explicitly authorize distribution.
