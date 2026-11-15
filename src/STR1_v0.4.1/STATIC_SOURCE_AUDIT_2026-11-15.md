# STR-01 v0.4.1 Tickmill DEMO/LIVE — static source audit

**Audit date:** 15 November 2026  
**Branch:** `feature/str01-v0.4.1-tickmill-demo`  
**Source tree:** `src/STR1_v0.4.1/MQL5/`  
**Build ID:** `STR1_OBSERVER_0.4.1_TICKMILL_READONLY`  
**Schema:** `STR1_SCHEMA_4.1`  
**Disposition:** Final restarted static source/schema checks PASS after correction of the exporter source-path separator. MetaEditor compilation, native MT5 execution and Tickmill LIVE/DEMO observer runtime remain NOT RUN. This is not a release approval. MetaEditor compilation, native MT5 execution and Tickmill DEMO/LIVE observer runtime remain NOT RUN. This is not a release approval.

## 1. Version and broker scope

The active candidate is a dedicated v0.4.1 source tree. The original `src/STR1_v0.4.0/` source is preserved separately as historical source lineage. The owner confirms v0.4.0 was never run on Exness DEMO; no v0.4.0 Exness runtime capture or export exists. The completed v0.3.0 Exness DEMO evidence remains a separate, immutable historical dataset.

The v0.4.1 profile supports two explicitly selected Tickmill MT5 account environments. LIVE is the primary current data-collection environment; DEMO remains active as an optional, separately labelled profile. The source supports both:
- `TICKMILL_DEMO` requires `ACCOUNT_TRADE_MODE_DEMO`;
- `TICKMILL_LIVE` requires `ACCOUNT_TRADE_MODE_REAL`.

Both profiles require exact `InpExpectedCompany` and `InpExpectedServer` pins matching `ACCOUNT_COMPANY` and `ACCOUNT_SERVER` byte-for-byte, including case and whitespace. The company must also pass the Tickmill brand-token check, and the symbol must be in the EURUSD family with its exact suffix recorded. The default is `UNSELECTED`; mismatched DEMO/REAL mode, CONTEST, unknown profiles, wrong company/server and non-EURUSD symbols fail closed. The EA and exporter use the same validator. Each CSV row carries the selected profile, observed company/server and actual account mode. Observer filenames include the selected profile. Before opening any export output, the exporter derives the source raw_quotes path from selected profile/tester/run ID, verifies the exact 36-column header and checks all 11 source identity fields against the connected account and export request; a cross-profile source capture is refused. Export filenames also include selected profile, symbol, source run ID and output ID.

### Final post-correction check — exporter source path

A deeper review found that the exporter source-path join was over-escaped in the MQL5 string literal, producing a different runtime path separator from the observer's `RunFilePath()`. This could have caused the exporter to refuse a valid source capture. The literal was corrected to use the same single runtime directory separator as the observer.

After this correction, the full 13-file static audit was restarted from the source set. The observer and exporter path literals now match; the EA's default `InpOutputFolder` and exporter's default `InpSourceFolder` also match. The source capture is checked before output files are created. MetaEditor and filesystem runtime behavior remain unverified until the compile/native/runtime gates pass.

## 2. Static source results

| Check | Result |
|---|---:|
| MQL5 source/include files scanned | 13 |
| Lexical delimiter/string/comment issues | 0 |
| Project-local include references | 29 |
| Unresolved project-local includes | 0 |
| Distinct custom `Str1*` call names | 41 |
| Missing custom `Str1*` definitions | 0 |
| EA `g_*` references | 113 |
| Matching EA `g_*` declarations | 113 |
| Native assertion calls | 170 |
| Native test functions | 21 |
| Test functions not invoked by `OnStart()` | 0 |
| Exness-specific broker identifiers in active source | 0 |
| Order/position execution API references in EA/exporter | 0 |

The single `v0.4.0` string remaining in the active include tree is a source-lineage comment in `BuildInfo.mqh`, not a broker profile or runtime identifier.

## 3. CSV writer/header reconciliation

Each EA row begins with the 11-field `STR1_ID_FIELDS` prefix; each exporter row begins with the 10-field `STR1_EXPORT_ID_FIELDS` prefix.

| Stream | Header fields | Writer fields | Result |
|---|---:|---:|---|
| Events | 34 | 34 | PASS |
| Raw quotes | 36 | 36 | PASS |
| OnTick callbacks | 21 | 21 | PASS |
| Feature samples | 41 | 41 | PASS |
| Poll log | 36 | 36 | PASS |
| Symbol snapshot | 16 | 16 | PASS |
| Run summary | 62 | 62 | PASS |
| Export ticks | 23 | 23 | PASS |
| Export chunks | 20 | 20 | PASS |
| Export summary | 23 | 23 | PASS |

All ten native `TestSchemaHeaders()` expected-width assertions also match the corresponding actual headers.

## 4. Native test coverage added

The native test source contains 170 source-authored `Check()` calls across 21 test functions. All 21 test functions are called from `OnStart()`.

New strategy-focused fixtures import the actual `FeatureEngine.mqh` and `TickMomentum.mqh` modules and cover:
- synthetic quote-buffer input and deterministic feature calculation;
- displacement, directional persistence, spread, elapsed-time velocity, total lookback-window duration, RMS per-change movement and maximum inter-tick gap;
- invalid tick size, insufficient lookback and zero elapsed-time rejection;
- BUY/SELL only after all provisional gates pass; rejected gap, spread, displacement and persistence gates return FLAT;
- invalid-feature rejection;
- explicit DEMO and LIVE profile success, account-mode mismatch rejection and CONTEST rejection;
- explicit DEMO/REAL account-mode mismatch, CONTEST and unknown account-mode rejection for both profiles;
- source-capture identity exact-match acceptance and DEMO/LIVE profile/account-mode mismatch rejection across all 11 identity fields;
- invalid strategy configuration (zero displacement/spread/gap/horizon limits and persistence threshold outside [0,1]) fails closed;
- malformed feature values (persistence outside [0,1], negative spread) fail closed;
- inclusive equality at the configured provisional boundaries;
- explicit `QUALITY_CANDIDATE_EDGE_NOT_MODELLED` outcome.

These are synthetic-data test fixtures in source. They have NOT been compiled or executed in MetaTrader 5.

## 5. Read-only and implementation boundaries

Static scans of the observer EA and exporter found no references to:
`OrderSend`, `OrderSendAsync`, `OrderModify`, `OrderDelete`, `PositionOpen`, `PositionClose`, `CTrade`, `MqlTradeRequest` or `MqlTradeResult`.

The EA and exporter remain read-only. A LIVE profile enables only market-data observation and local file output; it does not enable any trade operation. The symbol snapshot records account trade permission, account EA-trading permission, terminal AutoTrading state and the EA's own `MQL_TRADE_ALLOWED` checkbox state as metadata; these values do not gate read-only collection. Keep all AutoTrading permissions OFF for defence in depth. This audit does not prove runtime safety or MetaEditor acceptance.

The current `CTickMomentumStrategy` validates configuration and feature inputs, and only returns BUY/SELL when every provisional gate passes; rejected setups are FLAT. `InpMaxFeatureHorizonMs` defaults to 0 (UNCALIBRATED), which blocks provisional candidates with `LOOKBACK_HORIZON_UNCALIBRATED`; `InpEvaluateResearchSignals` defaults false. Read-only collection remains enabled. Its raw score (absolute displacement × persistence) is not expected return, probability, net edge or money. It does not implement calibrated cost/edge estimation, protective stops, exits, broker order handling or portfolio risk. See [STR-01 Strategy Specification v0.1.0](../../docs/STR01_STRATEGY_SPECIFICATION_v0.1.0.md).

## 6. Hard gates still open

| Gate | Status |
|---|---|
| MetaEditor compile of observer EA | NOT RUN |
| MetaEditor compile of CopyTicksRange exporter | NOT RUN |
| MetaEditor compile of native-test script | NOT RUN |
| Native execution of all 170 assertions | NOT RUN |
| Tickmill `ACCOUNT_COMPANY` / `ACCOUNT_SERVER` confirmation | NOT RUN |
| Tickmill DEMO/LIVE profile smoke tests | NOT RUN |
| 45–60 minute ARMED DEMO/LIVE captures | NOT RUN |
| Profile- and source-run-matched Tickmill CopyTicksRange export and row-by-row reconciliation | NOT RUN |
| Controlled DEMO retry/split/disconnect recovery tests | NOT RUN |
| EX5/source/config SHA-256 provenance package | NOT AVAILABLE |
| Strategy calibration, chronological OOS and profitability evidence | NOT AVAILABLE |
| Community distribution / live approval | NOT APPROVED |

Until compile and native-test gates are completed and reviewed, do not install the candidate on either account mode. After they pass, a LIVE account may be selected for read-only data observation using the exact LIVE profile and pins. Keep MT5 Algo Trading OFF and leave the EA's Allow Algo Trading permission unchecked. The observer contains no order APIs; do not distribute it as a release.
