# TickScalper E0/E1/E2 native MetaEditor and source-policy acceptance — 18 November 2026

## Latest result

**PASS — E0: 51/51 source-policy tests; E1/E2: 75/75 source-policy tests; native MetaEditor compiled E0 and E1/E2 targets with 0 errors and 0 warnings.**

- PR #14: https://github.com/Flux-web3/TickScalper/pull/14
- PR #14 head: `f42420030c5ae432a2136bd2f0b13e58b64e33f7`
- PR #14 base (PR #13 head): `bde3c6df479e4538346da10088b347725e98bdf5`
- PR #14 merge-context build commit: `dafc715b1f1f09984ba8e1dd9e4d095b352f7c5b`
- PR #14 remains open and unmerged; PR #13 also remains open and unmerged.
- E0 source-policy run: [44366209675](https://github.com/Flux-web3/TickScalper/actions/runs/44366209675), 51 tests, `OK`.
- E1/E2 source-policy run: [44366209493](https://github.com/Flux-web3/TickScalper/actions/runs/44366209493), 75 tests, `OK`.
- Native MetaEditor run: [44366209444](https://github.com/Flux-web3/TickScalper/actions/runs/44366209444), full workflow success.
- MetaEditor / MT5 terminal: 5.0.0.6324.

## Compile results

| Target | Compiler result | EX5 SHA-256 |
| --- | --- | --- |
| E0 `STR1_DemoExecutionHarness` | 0 errors / 0 warnings | `EB0D91A2D5FD637572E011FDCF66C89FAC216E624431B6375BB0D5C09C1E068A` |
| E1/E2 `STR1_ExecutionCore_CompileProbe` | 0 errors / 0 warnings | `9D8536E4F2A9B2E33B2B6D343C363C69F2D454F9B97BB3E45EA0BE2E478705EA` |

Build artifact: [14455584636](https://github.com/Flux-web3/TickScalper/actions/runs/44366209444/artifacts/14455584636).

The package includes the E0 MQ5 and EX5, E0 compiler log, E1/E2 compile probe MQ5 and EX5, all three E1/E2 shared headers, E1/E2 compiler log, compile-results JSON, build environment and manifest. MetaEditor produced `Result: 0 errors, 0 warnings` for each target. The manifest records the two binary hashes and file hashes; the artifact ZIP SHA-256 is `ef0f366cb1e2273cbfbc860337cb272f99c9e4e2eb62a3ec9f2de77b226f0c56`.

## Safety corrections included in PR #14

### E0 close lifecycle

Automatic close retry is now restricted to three explicit transient rejection codes: `TRADE_RETCODE_REQUOTE`, `TRADE_RETCODE_PRICE_CHANGED`, and `TRADE_RETCODE_PRICE_OFF`, after checking that no close order is pending.

- `TRADE_RETCODE_DONE` is never resent while the position remains visible; the EA allows up to 10 seconds for terminal/broker reconciliation, then escalates to manual intervention.
- `DONE_PARTIAL`, `PLACED`, timeout, connection, generic error and unrecognised outcomes are not automatically retried.
- Known non-transient rejections are not automatically retried.
- Position/history reconciliation remains mandatory before marking the run flat/PASS.

### E1 request quote timestamp

The adapter requires a positive tick millisecond timestamp and preserves the exact `MqlTick.time_msc` used to construct the request in `STR1_ExecutionReport.request_quote_time_msc`. The previous `TimeTradeServer()*1000` whole-second approximation is removed.

## Interpretation and remaining tests

This establishes source-policy regression coverage and native MQL5 compilation/code generation. It does **not** establish runtime behaviour of `FILE_COMMON`, shared locking, reconnect/restart recovery, broker order acceptance, demo/live execution parity, or strategy performance.

Still required:

1. Run the E0 harness on the actual Tickmill-Demo terminal, unarmed, on the exact EURUSD and XAUUSD Market Watch symbols (one chart per symbol), and preserve the identity/contract preflight CSVs and Experts/Journal logs.
2. Run the E0 negative preflight matrix, including wrong company/server/account mode/symbol, permissions, stale/excessive spread, invalid arm token, invalid cost inputs and pre-existing positions/orders.
3. Only after symbol contract and account-specific costs/risk values have been verified, run controlled one-shot DEMO BUY/SELL lifecycle tests for each instrument, with fresh Run IDs/Magic Numbers and complete position-history reconciliation.
4. Execute E1/E2 no-trade compile probe in the actual Tickmill-Demo terminal; verify exact identity, symbol metadata and ledger initialization.
5. Run native ledger replay, malformed/tampered-row handling, restart/crash recovery, same-host multi-chart/multi-terminal lock contention, reservation-state, daily-loss, risk-boundary and HALT/CLEAR tests.
6. Only after E0 mechanical lifecycle and E1/E2 runtime gates pass, implement and test STR-01 TradeIntent integration through the shared adapter.

The E1/E2 compile probe is no-trade: it initializes/validates the account-scoped ledger and prints account/symbol metadata, but it does not evaluate a TradeIntent or send any order. The current PRs remain unmerged. No LIVE execution or community distribution is approved.
