# E1/E2 native MetaEditor compile evidence — 18 November 2026

## Result

**PASS — both the E0 harness and the E1/E2 no-trade compile probe generated EX5 files with 0 errors and 0 warnings.**

- Native build workflow: [GitHub Actions run 44343551245](https://github.com/Flux-web3/TickScalper/actions/runs/44343551245)
- Build artifact: [TickScalper-MetaEditor-build](https://github.com/Flux-web3/TickScalper/actions/runs/44343551245/artifacts/14445710679)
- MetaEditor: 5.0.0.6324
- MT5 terminal: 5.0.0.6324
- PR #13 head at the build: `0087bb0c9515b6c5c5ca851607ae7cd0f96d3170`
- GitHub Actions manifest source commit is the pull-request merge ref; the packaged source files and shared include files are independently hash-verified against the PR branch.

## Compile results

| Target | Compiler result | EX5 SHA-256 |
| --- | --- | --- |
| E0 `STR1_DemoExecutionHarness` | 0 errors / 0 warnings | `F32A8BF128D38272B2BDC381255F838658235275C9364356BB8A493D07D5C2B1` |
| E1/E2 `STR1_ExecutionCore_CompileProbe` | 0 errors / 0 warnings | `48F24F8C9A3EB256AC6246F5BFFC9C69773D9F6B0F084516406F788E02A6641D` |

The artifact ZIP digest is `sha256:e7fab905c1cce376224e3308a0f459f7c55565d134c63f1ca14456399cd9b3a1`. The inner compiled package contains both EX5s, the corresponding MQL5 source, the three shared include files, compiler logs, build environment record, and a hash manifest. Every manifest file hash was independently verified after downloading the artifact.

## Interpretation and remaining tests

This proves MQL5 compilation and code generation only. The probe is a no-trade script; its compile does not prove the FILE_COMMON ledger behaves correctly in a terminal or that the broker accepts trading requests.

Still required:
1. Execute the no-trade compile probe in a native MT5 terminal and confirm its account identity and ledger initialization output.
2. Native ledger replay, malformed/tampered-row handling, restart/crash recovery across reservation states, and same-host two-chart/two-terminal lock contention.
3. Risk-boundary, stale quote, pending-order, missing-stop, kill-switch and emergency-close/recovery tests.
4. Complete E0 Tickmill-Demo paired EURUSD/XAUUSD BUY and SELL lifecycle acceptance before connecting STR-01 or STR-02 to the shared adapter.

The compile probe and shared execution core are **not** strategy signals, are not yet production-approved, and do not authorize LIVE execution or community distribution.
