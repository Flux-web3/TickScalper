# TickScalper E0/E1/E2 native MetaEditor and source-policy acceptance — 18 November 2026

## Latest result

**PASS — E0: 52/52 source-policy tests; E1/E2: 75/75 source-policy tests; native MetaEditor compiled E0 and E1/E2 targets with 0 errors and 0 warnings.**

- PR #14: https://github.com/Flux-web3/TickScalper/pull/14
- PR #14 tested head: `c5ba5e6de29b61990309939997e8afabc23dd1df`
- PR #14 base (PR #13 head): `bde3c6df479e4538346da10088b347725e98bdf5`
- PR #14 merge-context build commit: `01a22a26d9b2380e4ff24164ff595d39def7e372`
- PR #14 remains open and unmerged; PR #13 also remains open and unmerged.
- E0 source-policy: [run 44372866158](https://github.com/Flux-web3/TickScalper/actions/runs/44372866158), 52 tests, `OK`.
- E1/E2 source-policy: [run 44372865886](https://github.com/Flux-web3/TickScalper/actions/runs/44372865886), 75 tests, `OK`.
- Native MetaEditor: [run 44372865964](https://github.com/Flux-web3/TickScalper/actions/runs/44372865964), full workflow success.
- MetaEditor / MT5: 5.0.0.6325.

## Compile results

| Target | Compiler result | EX5 SHA-256 |
| --- | --- | --- |
| E0 `STR1_DemoExecutionHarness` | 0 errors / 0 warnings | `25CE488CFC3EE4346D0927CAE8B0CFF7C1791AB7090A3F9F3E5BED45903040BF` |
| E1/E2 `STR1_ExecutionCore_CompileProbe` | 0 errors / 0 warnings | `5F03D5EC4D17D30370AE719724DBB34DFA836E7D8213C6DA7451B248B47CB41F` |

Build artifact: [14459642297](https://github.com/Flux-web3/TickScalper/actions/runs/44372865964/artifacts/14459642297).

The package includes the E0 MQ5 and EX5, E0 compiler log, E1/E2 compile probe MQ5 and EX5, all three E1/E2 shared headers, E1/E2 compiler log, compile-results JSON, build environment and manifest. MetaEditor produced `Result: 0 errors, 0 warnings` for each target. The manifest has 11 file entries; all 11 hashes and byte counts were independently recomputed after download and matched. Artifact ZIP SHA-256: `fee031cd388a2c4500218e54bc5921599e142df427b62452b7ed56e32fc28e52`.

MetaEditor returned process exit code `1` for each single-file compile. This is expected: the MetaEditor CLI exit code is the count of successfully compiled files, so one successful target returns one. The build workflow does not incorrectly treat this as a failure; it requires the compiler result line to state 0 errors / 0 warnings and requires a freshly generated EX5. See [MetaEditor external compiler documentation](https://www.metatrader5.com/en/metaeditor/help/beginning/integration_ide) and [MQL5 moderator clarification](https://www.mql5.com/en/forum/521041).

## Safety corrections included in PR #14

### E0 close lifecycle

Automatic close retry is now restricted to three explicit transient rejection codes: `TRADE_RETCODE_REQUOTE`, `TRADE_RETCODE_PRICE_CHANGED`, and `TRADE_RETCODE_PRICE_OFF`, after checking that no close order is pending.

- `TRADE_RETCODE_DONE` is never resent while the position remains visible; the EA allows up to 10 seconds for terminal/broker reconciliation, then escalates to manual intervention.
- `DONE_PARTIAL`, `PLACED`, timeout, connection, generic error and unrecognised outcomes are not automatically retried.
- Known non-transient rejections are not automatically retried.
- Position/history reconciliation remains mandatory before marking the run flat/PASS.

### E0 exposure enumeration and EA removal

- A failed `PositionGetTicket()` or `OrderGetTicket()` enumeration is treated as unknown exposure and blocks entry; it is no longer interpreted as a clear symbol.
- EA removal enumerates every position on the chart symbol, rather than relying on one `PositionSelect(symbol)` result. Additional positions in hedging mode and unowned positions trigger manual intervention.
- Pending-order enumeration failure on EA removal also triggers manual intervention.

### E1 request quote timestamp

The adapter requires a positive tick millisecond timestamp and preserves the exact `MqlTick.time_msc` used to construct the request in `STR1_ExecutionReport.request_quote_time_msc`. The previous `TimeTradeServer()*1000` whole-second approximation is removed.

## Interpretation and remaining tests

This establishes source-policy regression coverage and native MQL5 compilation/code generation. It does **not** establish runtime behaviour of `FILE_COMMON`, shared locking, reconnect/restart recovery, broker order acceptance, demo/live execution parity, or strategy performance.

Still required:

1. Run the E0 harness on the actual Tickmill-Demo terminal, unarmed, on the exact EURUSD and XAUUSD Market Watch symbols (one chart per symbol), and preserve the identity/contract preflight CSVs and Experts/Journal logs.
2. Run the E0 negative preflight matrix, including wrong company/server/account mode/symbol, permissions, stale/excessive spread, invalid arm token, invalid cost inputs, pre-existing positions/orders and forced enumeration-failure test fixtures if available.
3. Only after symbol contract and account-specific costs/risk values have been verified, run controlled one-shot DEMO BUY/SELL lifecycle tests for each instrument, with fresh Run IDs/Magic Numbers and complete position-history reconciliation.
4. Execute E1/E2 no-trade compile probe in the actual Tickmill-Demo terminal; verify exact identity, symbol metadata and ledger initialization.
5. Run native ledger replay, malformed/tampered-row handling, restart/crash recovery, same-host multi-chart/multi-terminal lock contention, reservation-state, daily-loss, risk-boundary and HALT/CLEAR tests.
6. Only after E0 mechanical lifecycle and E1/E2 runtime gates pass, implement and test STR-01 TradeIntent integration through the shared adapter.

The E1/E2 compile probe is no-trade: it initializes/validates the account-scoped ledger and prints account/symbol metadata, but it does not evaluate a TradeIntent or send any order. The current PRs remain unmerged. No LIVE execution or community distribution is approved.
