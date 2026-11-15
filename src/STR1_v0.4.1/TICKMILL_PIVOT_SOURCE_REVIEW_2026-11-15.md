# STR-01 v0.4.1 Tickmill LIVE-first (DEMO retained) — final restarted source and documentation audit

**Review date:** 15 November 2026  
**Branch:** `feature/str01-v0.4.1-tickmill-demo`  
**Source tree:** `src/STR1_v0.4.1/MQL5/`  
**Build ID:** `STR1_OBSERVER_0.4.1_TICKMILL_READONLY`  
**Schema:** `STR1_SCHEMA_4.1`  
**Disposition:** Static source and schema audit PASS; MetaEditor compile, native MT5 execution and Tickmill DEMO/LIVE observer runtime NOT RUN. This is not a release approval.

## Final audit restart after exporter path correction — 15 November 2026

The deeper review found one source defect: the exporter joined `InpSourceFolder` to the source filename using an over-escaped MQL5 string literal. The resulting runtime separator did not match the observer's output path. The exporter literal was corrected to the same one-runtime-separator join used by the observer.

The entire static audit was then restarted against all 13 v0.4.1 MQL5 source/include files. The post-fix result is:

| Check | Final result |
|---|---:|
| Source/include files scanned | 13 |
| Lexical delimiter/string/comment issues | 0 |
| Include directives / distinct local include targets | 29 / 10 |
| Unresolved local includes | 0 |
| Distinct custom `Str1*` calls / definitions | 41 / 41 |
| Missing custom `Str1*` definitions | 0 |
| EA `g_*` references / declarations | 113 / 113 |
| Missing EA globals | 0 |
| Source-authored native assertions | 170 |
| Native test functions / invoked by `OnStart()` | 21 / 21 |
| Uninvoked test functions | 0 |
| CSV writer/header/schema-width pairs | 10 / 10 PASS |
| Order/position execution API references in EA/exporter | 0 |
| Exness-specific broker identifiers in active source | 0 |

The final path checks confirm that exporter and observer path separators match, their default source/output folders match, and the source identity check occurs before output creation. Both `TICKMILL_LIVE` and `TICKMILL_DEMO` profiles remain in the source, have matching account-mode gates and remain covered by the source test fixtures.

**Operational priority:** LIVE is the primary read-only data-collection path. DEMO remains active as an optional, separately labelled profile for community capture where appropriate and later demo execution tests. This does not remove DEMO or alter the source account-profile capability.

This is still a static audit. The 170 assertions have not been compiled or run in MT5. MetaEditor compile, native execution, profile preflight, runtime capture/reconciliation, EX5 provenance and release approval remain NOT RUN or NOT APPROVED.

## 1. Historical boundary and scope

The owner confirms STR-01 v0.4.0 was never run on Exness DEMO. No v0.4.0 Exness runtime capture, exporter output or test result exists. The prior Exness-only v0.4 runtime plan is superseded.

The original `src/STR1_v0.4.0/` tree and source branch remain preserved as historical, unrun source lineage. Completed v0.3.0 Exness DEMO Runs A/B/C remain separate, immutable historical evidence. They have not been deleted, rewritten or relabelled as Tickmill data.

The active successor is a dedicated `src/STR1_v0.4.1/` tree. It reuses the reviewed v0.4 collector/recovery implementation and supports explicitly selected Tickmill DEMO and LIVE account profiles for read-only observation.

## 2. Static source checks

| Check | Result |
|---|---:|
| MQL5 source/include files scanned | 13 |
| Delimiter, unterminated string/comment lexical issues | 0 |
| Project-local include references | 29 |
| Unresolved project-local includes | 0 |
| Distinct custom `Str1*` call names | 41 |
| Missing custom `Str1*` definitions | 0 |
| EA global `g_*` references | 113 |
| Matching EA global declarations | 113 |
| Native `Check()` assertion invocations | 170 |
| Native test functions | 21 |
| Test functions not invoked by `OnStart()` | 0 |
| Exness-specific broker identifiers in active source/include tree | 0 |
| Order/position execution API references in EA/exporter | 0 |

The 170 assertions include inherited observer support-component fixtures plus tests for the actual feature engine, provisional STR-01 momentum strategy, total-window horizon gate, uncalibrated-horizon rejection, unknown DEMO/LIVE account modes and source-capture identity matching. All 21 test functions are invoked by OnStart(). They remain source-authored: none has been compiled or executed in MetaTrader 5.

## 3. CSV writer/header and schema-width reconciliation

The second pass independently counted all row append calls, identity-prefix fields, header columns and in-terminal schema-width assertions.

| Stream | Writer fields | Header fields | Native schema assertion | Result |
|---|---:|---:|---:|---|
| Events | 34 | 34 | 34 | PASS |
| Raw quotes | 36 | 36 | 36 | PASS |
| OnTick callbacks | 21 | 21 | 21 | PASS |
| Feature samples | 41 | 41 | 41 | PASS |
| Poll log | 36 | 36 | 36 | PASS |
| Symbol snapshot | 16 | 16 | 16 | PASS |
| Run summary | 62 | 62 | 62 | PASS |
| Export ticks | 23 | 23 | 23 | PASS |
| Export chunks | 20 | 20 | 20 | PASS |
| Export summary | 23 | 23 | 23 | PASS |

**All ten row-writer/header pairs match, and all ten native schema-width assertions match.** This is static counting only; the writer paths and file APIs still require native runtime tests.

## 4. Tickmill profile gate and provenance

The source accepts two explicit profiles. `TICKMILL_DEMO` requires `ACCOUNT_TRADE_MODE_DEMO`; `TICKMILL_LIVE` requires `ACCOUNT_TRADE_MODE_REAL`. Each profile also requires non-empty `InpExpectedCompany` and `InpExpectedServer` values that match `ACCOUNT_COMPANY` and `ACCOUNT_SERVER` byte-for-byte, including case and whitespace; the company must contain the Tickmill brand token, and the symbol must begin with the configured `EURUSD` prefix. The default `UNSELECTED`, mismatched account-mode/profile pairs, CONTEST, unknown and unsupported profiles fail closed. The observer and exporter share the same validator. Every data row retains the selected profile and actual account mode. Observer filenames include the profile. The exporter now derives the raw-capture filename from selected profile/tester/run ID, verifies its 36-column header and checks all 11 source identity fields against the connected environment before creating output files. Cross-profile or mismatched source-run pairing fails closed. Export filenames include profile, symbol, source run ID and output ID. DEMO and LIVE datasets must be stored and analysed separately unless an explicit comparison protocol is used.

This is a conservative environment guard, not a substitute for recording the exact contracting legal entity and checking account eligibility/strategy permissions with Tickmill.

## 5. Read-only observer boundary

The EA and historical exporter contain no `OrderSend`, `OrderSendAsync`, `OrderModify`, `OrderDelete`, `PositionOpen`, `PositionClose`, `CTrade`, `MqlTradeRequest` or `MqlTradeResult` references.

Keep MT5 Algo Trading OFF and the EA's Allow Algo Trading permission unchecked. The snapshot records account trade permission, account EA-trading permission, terminal AutoTrading state and the per-program `MQL_TRADE_ALLOWED` state. The LIVE profile is permitted for read-only quote observation after compile/native gates; it does not permit trading. Do not distribute this source as a release.

## 6. STR-01 strategy module audit boundary

The current feature engine calculates displacement, directional persistence, elapsed-time velocity, total feature-window duration, RMS move, spread, maximum inter-tick gap and sample size; it fails closed for invalid tick size, incomplete/invalid time windows and non-finite features.

The current strategy module validates its configuration and feature values, then emits BUY/SELL only when all provisional validity, adjacent-gap, total-window-horizon, spread, displacement and persistence gates pass; every rejected setup reports FLAT with a machine-readable reason. `InpMaxFeatureHorizonMs` defaults to 0 (uncalibrated) and blocks candidates until calibrated; `InpEvaluateResearchSignals` defaults false while read-only collection remains available. Its positive result is explicitly labelled `QUALITY_CANDIDATE_EDGE_NOT_MODELLED`; it is not a trade instruction. The module still does not implement expected net edge, commission/slippage, stop/exit, position/cooldown, portfolio-risk or execution.

The native fixture source includes these actual modules and tests their deterministic behaviour with synthetic data. This does not establish strategy profitability or live performance.

## 7. Outstanding release gates

| Gate | Status | Required evidence |
|---|---|---|
| Static source/include resolution | PASS | This source audit |
| CSV writer/header widths and native schema assertions | PASS | Ten matching stream widths |
| Broker/profile source hardening | PASS (static) | Exact company/server pin checks and regression fixtures |
| MetaEditor compile | NOT RUN | EA, exporter and test script each compile with 0 errors / 0 warnings |
| Native MT5 synthetic tests | NOT RUN | 170 passed, 0 failed, complete Experts output |
| Tickmill DEMO/LIVE profile preflight | NOT RUN | Exact company/server, selected DEMO/REAL account mode, account type and symbol/contract metadata |
| Tickmill DEMO short smoke run | NOT RUN | Profile pinning, file creation, schemas and clean shutdown |
| Tickmill DEMO/LIVE uninterrupted captures | NOT RUN | 45–60 minutes after ARMED, complete streams and independent historical reconciliation |
| Controlled DEMO recovery/fault tests | NOT RUN | Frozen-bound recovery, reconnect, split/retry and cursor-prefix evidence |
| Binary provenance | NOT AVAILABLE | EX5 SHA-256, source revision, config hash and terminal/compiler builds |
| Strategy calibration/OOS | NOT RUN | Tickmill data, frozen parameter protocol, chronological untouched holdout and realistic cost stress |
| Community/live approval | NOT APPROVED | Separate release and live safety review |

## 8. Audit conclusion

The dedicated v0.4.1 tree is statically coherent at the include, custom-function, EA-global, CSV-width, schema-assertion and broker-scope levels. It is ready for the next **operator-side MetaEditor compile and native-test gate**, not for runtime use or release.

The 170 assertions are not yet test results. No Tickmill DEMO or LIVE observer run, strategy profitability result, EX5 build or live execution evidence exists. A LIVE observer run would collect actual live-account quote data only; it would not measure fills or slippage because it places no orders. Tickmill DEMO cannot establish live slippage; a controlled, minimum-size Tickmill LIVE execution pilot remains mandatory only after strategy, broker, execution and risk gates pass and the owner explicitly approves it.
