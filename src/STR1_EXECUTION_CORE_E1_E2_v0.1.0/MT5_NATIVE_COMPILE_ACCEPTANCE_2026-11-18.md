# TickScalper E0/E1/E2 source-policy and native MetaEditor acceptance — 18 November 2026

## Latest verified build

**PASS — E0 source-policy 52/52; E1/E2 source-policy 75/75; native MetaEditor built both the E0 harness and E1/E2 no-trade probe with 0 errors / 0 warnings.**

- Repository: `Flux-web3/TickScalper`
- [PR #10 — original E0 harness](https://github.com/Flux-web3/TickScalper/pull/10): open, unmerged.
- [PR #13 — E1/E2 shared execution and risk core](https://github.com/Flux-web3/TickScalper/pull/13): open, unmerged.
- [PR #14 — latest E0/E1 execution-safety hardening](https://github.com/Flux-web3/TickScalper/pull/14): open, unmerged.
- PR #14 tested code head: `8b42aea0fa255c75772b43b4ea415cb866ff354a`.
- Build-context commit used by the native compile workflow: `ecf4ccafcd4fb6c7b711840dabc4922646bc4a2f`.
- PR #14 base / PR #13 head: `bde3c6df479e4538346da10088b347725e98bdf5`.
- MetaEditor / MT5 version: `5.0.0.6325`.

## CI evidence

- E0 source-policy: [run 44373681266](https://github.com/Flux-web3/TickScalper/actions/runs/44373681266) — 52/52 tests passed.
- E1/E2 source-policy: [run 44373681358](https://github.com/Flux-web3/TickScalper/actions/runs/44373681358) — 75/75 tests passed.
- Native MetaEditor build: [run 44373687489](https://github.com/Flux-web3/TickScalper/actions/runs/44373687489) — workflow success; both targets generated fresh EX5 files with zero errors and zero warnings.
- The three workflow runs are associated with the tested PR #14 code head `8b42aea0fa255c75772b43b4ea415cb866ff354a`.

## Compile results and binary hashes

| Target | Compiler result | EX5 SHA-256 |
| --- | --- | --- |
| E0 `STR1_DemoExecutionHarness` | 0 errors / 0 warnings | `13042DE711A0D87AF5E7B05266647339A97AA9C82AF356902718A9C285979887` |
| E1/E2 `STR1_ExecutionCore_CompileProbe` | 0 errors / 0 warnings | `3644AB2EDEF2F531237114473170AEBB5A528C84A1E3EB87C9C2FCF3E0AB62E3` |

Current GitHub Actions artifact: [14460626299](https://github.com/Flux-web3/TickScalper/actions/runs/44373687489/artifacts/14460626299).

- Artifact ZIP SHA-256: `cc10305d2d3ba438ff9bcce0d4c686018fef63bf2ba42a3d7dcf878eeb5418ac`.
- Manifest entries: 11.
- Independent verification: all 11 entries' byte counts and SHA-256 values were recomputed after download and **11/11 matched**.
- The artifact contains E0 source and EX5, E1/E2 no-trade probe source and EX5, the three shared headers, both compiler logs, compile results, build environment and manifest.

MetaEditor returned process exit code `1` for each single-file compile. This is expected: it reports the number of successfully compiled files, one per invocation. The workflow checks the compiler log's `Result: 0 errors, 0 warnings` and verifies that a fresh EX5 exists. It does not rely on an assumed zero process exit code. References: [MetaEditor external compiler documentation](https://www.metatrader5.com/en/metaeditor/help/beginning/integration_ide) and [MQL5 moderator clarification](https://www.mql5.com/en/forum/521041).

## Safety corrections in PR #14

### E0 close lifecycle

- Automatic close retry is limited to explicit transient price/quote rejections: `TRADE_RETCODE_REQUOTE`, `TRADE_RETCODE_PRICE_CHANGED`, and `TRADE_RETCODE_PRICE_OFF`, after verifying that no close order remains pending.
- A `TRADE_RETCODE_DONE` response is not resent while the position remains visible. The harness waits up to 10 seconds for reconciliation, then requires manual intervention.
- `DONE_PARTIAL`, `PLACED`, timeout, connection, generic error, unknown outcomes and known non-transient rejections are not automatically retried.
- Final flat/PASS still requires matching position history, not merely a flat chart.

### E0 exposure enumeration and EA removal

- Failed position or order enumeration is treated as unknown exposure and blocks entry.
- EA removal checks every position on the chart symbol, including additional positions in hedging mode and positions owned by another Magic Number.
- Incomplete enumeration, a pending order, or unresolved UNKNOWN/CLOSING state triggers manual intervention.

### E1 request quote timestamp

- The adapter requires a positive `MqlTick.time_msc`.
- It preserves the exact millisecond timestamp of the quote used to construct the request in `STR1_ExecutionReport.request_quote_time_msc`, before `OrderCheck()`.
- The previous whole-second `TimeTradeServer()*1000` approximation is removed.

## What this proves — and what it does not

This evidence proves source-policy regression checks and native MQL5 compilation/code generation for the tested source revision. It does **not** prove Tickmill broker-connected runtime behaviour, order acceptance, live execution parity or strategy profitability.

Still outstanding:

1. E0 attach/load and unarmed metadata preflight in the actual Tickmill-Demo terminal on the exact EURUSD and XAUUSD Market Watch symbols.
2. E0 negative preflight cases, with no order submission.
3. After the owner reviews the metadata and approves account-specific inputs: supervised DEMO BUY/SELL lifecycle tests and full request/order/deal/position-ID/server-SL/close/history/flat reconciliation.
4. E1/E2 no-trade probe in the actual terminal, followed by ledger replay, malformed/tampered-row handling, restart/crash recovery and same-host lock-contention tests.
5. E1/E2 risk-boundary, HALT/CLEAR, emergency-close and manual-recovery runtime tests.
6. Only after the preceding E0 and E1/E2 gates pass: STR-01 TradeIntent integration through the shared adapter.

The E1/E2 compile probe contains no order-submission or position-close call. It only initializes/validates the ledger and prints account/symbol metadata. PR #10, #13 and #14 remain open and unmerged. No LIVE execution, community distribution or profitability claim is approved.

## Next owner action

Use the latest [E0 DEMO preflight package, artifact 14460626299](https://github.com/Flux-web3/TickScalper/actions/runs/44373687489/artifacts/14460626299). Attach only with `InpArmExecution=false`, collect separate EURUSD and XAUUSD event/summary CSVs, and submit the logs and settings under:

`evidence/project-owner/runtime-execution-e0/<TESTER-ID>/<RUN-ID>/`

The required files and upload steps are in [docs/GITHUB_WORKFLOW.md](https://github.com/Flux-web3/TickScalper/blob/feature/str01-e0-e1-execution-safety-hardening-v0.1.1/docs/GITHUB_WORKFLOW.md). Do not arm an order during this first metadata-only test.
