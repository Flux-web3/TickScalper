# STR-01 — Current testing and release protocol

**Status date:** 15 November 2026  
**Schema:** `STR1_SCHEMA_4.1`  
**Active observer candidate:** Tickmill DEMO/LIVE read-only observer `STR1_OBSERVER_0.4.1_TICKMILL_READONLY`  
**Branch:** [feature/str01-v0.4.1-tickmill-demo](https://github.com/Flux-web3/TickScalper/tree/feature/str01-v0.4.1-tickmill-demo)  
**Broker scope:** Tickmill MT5 DEMO or LIVE; explicit profile selection mandatory  
**Initial instrument:** EURUSD family; exact symbol suffix must be recorded  
**Mode:** Read-only observer

## 1. Corrected project record and active decision

The owner confirms the v0.4.0 observer was **never run on Exness DEMO**. No v0.4.0 Exness runtime capture, session or exporter dataset exists. Any previous plan to perform v0.4.0 runtime testing on Exness is superseded.

The v0.3.0 Exness DEMO evidence round is complete and remains preserved as historical evidence. Do not edit those files or relabel them as Tickmill data.

The active observer supports two explicit Tickmill account profiles for read-only data collection: `TICKMILL_DEMO` and `TICKMILL_LIVE`. It reuses reviewed v0.4.0 collector/recovery engineering. The selected profile must match the actual terminal account mode; both profiles are pinned to exact company/server strings. It is not compiled, natively tested or run in MT5 yet.

## 2. Active workstreams

### Workstream A — STR-01 strategy specification

See [STR-01 Strategy Specification v0.1.0](https://github.com/Flux-web3/TickScalper/blob/feature/str01-v0.4.1-tickmill-demo/docs/STR01_STRATEGY_SPECIFICATION_v0.1.0.md). It defines the momentum-continuation hypothesis, quote features, BUY/SELL/FLAT framework, mandatory gates, executable-price cost model, candidate protective-stop and exit model, parameter registry, deterministic replay and out-of-sample acceptance. Numeric parameters remain uncalibrated and block execution.

### Workstream B — Tickmill DEMO/LIVE read-only observer

See [v0.4.1 Tickmill DEMO/LIVE observer specification](https://github.com/Flux-web3/TickScalper/blob/feature/str01-v0.4.1-tickmill-demo/docs/V0.4.1_TICKMILL_DEMO_OBSERVER_SPEC_2026-11-15.md). The observer remains read-only. It supports separately selected Tickmill DEMO and LIVE account profiles, pins exact Tickmill company/server/account mode and EURUSD symbol, captures raw ticks and callback events separately, performs bounded recovery, and exports/reconciles intervals only against the matching account profile.

## 3. Tickmill profile preflight

Choose the `InpBrokerProfile` explicitly. `TICKMILL_DEMO` requires `ACCOUNT_TRADE_MODE_DEMO`; `TICKMILL_LIVE` requires `ACCOUNT_TRADE_MODE_REAL`. The default `UNSELECTED` is intentionally rejected. Before attaching the observer, capture the following from the selected Tickmill terminal:

- `ACCOUNT_COMPANY` exactly as returned by MT5; copy it verbatim into `InpExpectedCompany`. The validator compares byte-for-byte; do not alter case or add whitespace.
- `ACCOUNT_SERVER` exactly as returned by MT5; copy it verbatim into `InpExpectedServer`. The validator compares byte-for-byte; do not alter case or add whitespace.
- Account type (record the actual account product/type label; e.g. Raw Demo, Raw Live, Classic Demo or Classic Live).
- Account currency, margin mode, leverage and trade mode.
- Exact EURUSD Market Watch symbol, including suffix/prefix.
- Point, digits, trade tick size/value, contract size, volume min/max/step/limit, stop/freeze levels, execution and filling modes, session schedule and spread mode.
- Terminal build and MetaEditor/compiler build.
- Pseudonymous Tester ID, PC timezone label, OS time-sync status and session label.

Do not upload passwords, investor passwords, account numbers, email addresses or identity documents. Redact account login identifiers from screenshots. Verify the exact contracting entity, Nigeria onboarding eligibility and account permissions before funding or live use.

## 4. Observer compile and native-test gates

Compile individually in MetaEditor:

1. `src/STR1_v0.4.1/MQL5/Experts/TickScalper_STR1.mq5`
2. `src/STR1_v0.4.1/MQL5/Scripts/STR1_CopyTicksRange_Export.mq5`
3. `src/STR1_v0.4.1/MQL5/Scripts/STR1_NativeTests.mq5`

Required result: **zero errors and zero warnings for all three**. Archive full compile transcripts and the exact MetaEditor About/compiler build.

Then execute the native test script on a chart with synthetic fixtures only. It tests the actual feature engine and provisional STR-01 momentum module as well as observer support components. The strategy module must fail closed on invalid config/features, enforce the separate total lookback-window horizon, and return FLAT for rejected setups. `InpMaxFeatureHorizonMs=0` means uncalibrated; research-signal evaluation defaults OFF. All 170 assertions across 21 invoked test functions must pass with zero failures. Capture the full Experts output, including the summary line. Source-authored assertions are not evidence of native execution.

## 5. Tickmill DEMO/LIVE data-collection gates

After compile and native acceptance:

1. Run a short smoke capture on the explicitly selected account profile. Validate profile/account-mode matching, exact company/server pins, symbol metadata, schemas, file creation and shutdown.
2. Capture 45–60 minutes after ARMED on DEMO and/or LIVE. A LIVE capture is permitted because the EA only reads market data and writes local files; it has no order/position operations.
3. Export the exact CopyTicksRange interval from the same selected account environment and independently reconcile every raw quote record. Before creating output files, the exporter derives the source raw_quotes.csv filename from selected profile, Tester ID and source run ID, verifies the exact 36-field header, and compares all 11 source identity fields against the connected terminal and requested export. Cross-profile, wrong-run, wrong-server, wrong-account-mode, wrong-symbol or stale-source mismatches fail closed. If the EA's InpOutputFolder differs from its default, set the exporter's InpSourceFolder to that same directory. Do not cross-export between DEMO and LIVE.
4. Test normal recursive splits, exact-full buffers, empty child intervals, request/depth/aggregate limits, timeout/retry and active-millisecond prefix reconciliation.
5. Perform forced connection-loss/reconnect recovery only on DEMO. Do not deliberately interrupt a LIVE terminal for fault injection; capture naturally occurring LIVE interruptions separately.
6. Review raw flags/Bid/Ask values without rewriting them; record all quality anomalies.
7. Verify row counts, first/last timestamps, duplicates, gaps, field equality, queue counters, write failures, flush outcome and final run status.
8. Bind every run to exact source revision, build ID, schema, config hash, EX5 SHA-256, terminal build, compiler build, selected profile and actual account mode.

Keep DEMO and LIVE runs separate. Tickmill reports demo price updates may differ from LIVE and demo does not reproduce slippage, so do not treat one as a substitute for the other.

A run is not PASS merely because the UI says ARMED or the summary says VALID_COMPLETE. Independent reconciliation and all stream-integrity gates must pass.

## 6. Trading strategy validation is separate

The observer does not place trades. STR-01 numeric strategy calibration, deterministic historical replay, chronological out-of-sample evaluation and the central execution engine are separate work. No trading APIs should be added to this observer.

Tickmill DEMO fills are simulated and do not establish live slippage. The read-only LIVE observer collects actual live-account quote updates but does not place orders and therefore does not measure fill quality or slippage. A controlled minimum-size Tickmill LIVE execution pilot remains a separate, future gate only after strategy, broker-permission, execution and risk gates are approved.

## 7. Preserved historical evidence

- v0.3.0 evidence and historical exports: [owner evidence archive](../evidence/project-owner/runtime-smoke-test/STR1_v0.3.0/).
- v0.3.0 final reconciliation: [report](../evidence/project-owner/runtime-smoke-test/STR1_v0.3.0/FINAL_RECONCILIATION_AND_NEXT_ITERATION_2026-11-13.md).
- Original v0.4.0 source-only branch: [feature/str01-v0.4.0](https://github.com/Flux-web3/TickScalper/tree/feature/str01-v0.4.0). It was never run on Exness DEMO. It remains a source-lineage reference only.
- Active Tickmill successor: [feature/str01-v0.4.1-tickmill-demo](https://github.com/Flux-web3/TickScalper/tree/feature/str01-v0.4.1-tickmill-demo); source tree: `src/STR1_v0.4.1/MQL5/`.

Keep MT5 Algo Trading OFF and the observer EA's Allow Algo Trading setting unchecked. Do not distribute or install any unapproved candidate.
