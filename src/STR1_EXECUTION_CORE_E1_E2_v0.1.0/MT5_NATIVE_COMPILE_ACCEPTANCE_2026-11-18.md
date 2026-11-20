# E1/E2 native MetaEditor and source-policy acceptance — 18 November 2026

## Result

**PASS — 74/74 E1/E2 source-policy tests; E0 and E1/E2 MetaEditor builds both generated EX5 with 0 errors and 0 warnings.**

- PR #13: https://github.com/Flux-web3/TickScalper/pull/13
- Reconciled PR head: `45b3560a07b0a8a3c53b511b611fa81d75b7e2d5`
- PR branch now includes the current E0 baseline as its first parent; compare against the E0 base branch reports 0 commits behind.
- Source-policy PR run: [44348993449](https://github.com/Flux-web3/TickScalper/actions/runs/44348993449), 74 tests passed, `OK`.
- Native MetaEditor PR run: [44348993515](https://github.com/Flux-web3/TickScalper/actions/runs/44348993515), full workflow success.
- MetaEditor / MT5 terminal: 5.0.0.6324.

## Compile results

| Target | Compiler result | EX5 SHA-256 |
| --- | --- | --- |
| E0 `STR1_DemoExecutionHarness` | 0 errors / 0 warnings | `D547A7B6364F96542EC95F717145F34CC2C243A1864DDF81963952F1D0604A08` |
| E1/E2 `STR1_ExecutionCore_CompileProbe` | 0 errors / 0 warnings | `D9108518859F66C6B1A109FADB5FFFCAFB7858C60037AAA2C174307930AB36FC` |

Build artifact: [14446713491](https://github.com/Flux-web3/TickScalper/actions/runs/44348993515/artifacts/14446713491).

The package contains both EX5 files, corresponding MQ5 source, all three E1/E2 shared include files, compiler logs, compile-results JSON, build-environment record and manifest. The manifest source commit is `b00633d43ca437f7ac8d3e87a81a0464cb6aab94`, representing the GitHub PR build merge context. The tested PR head is `45b3560a07b0a8a3c53b511b611fa81d75b7e2d5`. Every manifest file hash was independently recomputed and matched after download.

## Interpretation and remaining tests

This establishes source-policy and native MQL5 compilation/code generation. It does not establish runtime behaviour of FILE_COMMON, cross-chart lock correctness, broker acceptance, or strategy profitability.

Still required:
1. Run the no-trade E1/E2 compile probe in a native Tickmill-Demo terminal and verify account identity, ledger initialization and exact EURUSD/XAUUSD symbol profiles.
2. Native ledger replay, malformed/tampered-row handling, restart/crash recovery, same-host two-chart/two-terminal lock contention and reservation lifecycle tests.
3. Risk-boundary, stale quote, pending-order, missing-stop, HALT/CLEAR, emergency-close and manual recovery tests.
4. Complete E0 Tickmill-Demo unarmed preflight/negative matrix and paired EURUSD/XAUUSD BUY/SELL lifecycle acceptance before connecting STR-01 or STR-02 strategy intents to the shared adapter.

The E1/E2 compile probe is a no-trade script. It initializes/validates the ledger and reports account/symbol metadata, but sends no order. The shared execution core is not yet connected to STR-01/STR-02. This code is not LIVE approved and is not approved for community distribution.
