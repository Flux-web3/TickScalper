# STR-01 Observer v0.4.2 — Tickmill DEMO/LIVE read-only observer

**Build ID:** `STR1_OBSERVER_0.4.2_TICKMILL_READONLY`  
**Branch:** `feature/str01-v0.4.2-inputs-dropdown`  
**Source revision statically audited:** `ad6e26c1ba1be38512d056a91b272b95c9ec1180`  
**Status:** Static audit PASS; 17 Nov evidence: all three MetaEditor compiles PASS (0 errors/0 warnings), native synthetic tests PASS (170/0), Tickmill LIVE observer run VALID_COMPLETE, and 3,496/3,496 source/export tick rows independently matched. Data quality REVIEW_REQUIRED due to 69 BID and 1 ASK flag-without-change observations (owner confirms zero spread is expected on this Tickmill Raw account and is not a data-quality fault); separate smoke run missing; only long capture is 67:37.994 (outside 45–60 min); EX5 hash text record incomplete; tester release NOT APPROVED  
**Scope:** Tickmill MT5 LIVE primary; DEMO retained as an optional, explicitly selected profile; EURUSD family only  
**Mode:** Read-only observer; no trade execution or position management  
**Schema:** `STR1_SCHEMA_4.2`

This is a separate successor source tree based on the reviewed v0.4.1 implementation. The v0.4.1 source, compiled-file evidence and recorded hashes remain unchanged. v0.4.2 requires its own compile, native-test run and EX5 hashes.

## Inputs changed

### Account Company — automatic

There is no manual Account Company input. The EA and exporter read the connected account's company using `AccountInfoString(ACCOUNT_COMPANY)`, require a non-empty value and check that it contains the Tickmill brand token. The actual company value remains recorded in the account identity and CSV rows.

### Account Server — dropdown

The dropdown offers:

- `Tickmill-Demo`
- `Tickmill-Live`
- `live.mt5tickmill.com` (Tickmill's alternative live connection host)

The selection is checked against the actual `ACCOUNT_SERVER` value reported by MT5. When the live-host option is selected, the validator accepts the canonical `Tickmill-Live` server name or the literal hostname. A DEMO/LIVE server option that conflicts with the selected Broker Profile is rejected.

### Account Label — dropdown

The dropdown offers **Raw Demo**, **Raw Live**, **Classic Demo** and **Classic Live**. Select the label shown for the account in your Tickmill Client Area. Its DEMO/LIVE part must agree with the separate Broker Profile.

Raw/Classic is declared metadata, not independently verified broker data: standard MT5 account properties expose company, server and account mode, but not Tickmill's Raw/Classic product classification.

### Broker Profile — unchanged

The separate `TICKMILL_DEMO` / `TICKMILL_LIVE` selection remains mandatory. DEMO must match `ACCOUNT_TRADE_MODE_DEMO`; LIVE must match `ACCOUNT_TRADE_MODE_REAL`. Company and server checks are automatic/selection-based. No profile auto-fallback is introduced.

## Safety and data integrity

- The actual company, actual server, account mode and selected Broker Profile remain in the 11-field data identity prefix.
- Account Label selection is mandatory, recorded as metadata and cross-checked against the selected DEMO/LIVE profile.
- Server selection is mandatory and must match the connected MT5 account under the defined live-host alias rule.
- DEMO and LIVE captures remain separate datasets.
- The observer and historical exporter remain read-only.
- Observer output is versioned under `TickScalper/STR1_v0.4.2_Tickmill_ReadOnly`; native tests use a separate v0.4.2 scratch folder.

## Static verification

The final v0.4.2 static audit covers all 13 MQL5 source/include files at revision `ad6e26c1ba1be38512d056a91b272b95c9ec1180`:

- 0 lexical delimiter/string/comment issues.
- 29 include directives; 0 unresolved local includes.
- 45/45 custom `Str1*` functions resolved.
- Exporter `COMPLETE` is not a source-vs-export reconciliation PASS. The separate `Tools/validate_capture_bundle.py` referenced in an earlier source comment is not present in this candidate branch or the v0.4.1 base tree; an independently executable validator and its exact location/version remain a blocking open gate.
- 113/113 EA global references declared.
- 21 native test functions; all 21 invoked; 170 source assertions retained.
- All 10 CSV writer/header widths match.
- 0 order/position execution API references in the observer EA and exporter.
- 0 manual company/server input references in the active MQL5 source.
- All 30 MQL5 input help comments are within the documented 63-character limit (longest: 61 characters).

Static checks do not establish MetaEditor compiler acceptance or runtime behaviour.

## Long-term historical testing with MT5 Strategy Tester

Use MT5 Strategy Tester as the main MT5-native historical replay and EA backtesting environment when testing months or years of market conditions. For tick-sensitive scalping, use **Every tick based on real ticks** for final validation, but audit the actual tick coverage for the exact symbol, server and date range. Missing or rejected real-tick minutes can be generated from M1 bars. Do not rely on the report's History Quality percentage alone; inspect the tester Journal for absent/discarded real ticks and generated-minute messages. A recent MQL5 analysis dated 19 October 2026 documents why this distinction matters.

Use M1 OHLC or Open prices only for fast, coarse screening of bar-driven logic, not as final tick-scalping validation. Split long tests into windows when the real-tick coverage changes, and keep generated-tick periods separately labelled. Check Bid/Ask/spread seen by the EA, configure commission and other costs separately, and do not treat tester output as proof of live latency or execution quality. MQL5 documents that zero/negative historical spread may be replaced with the last known spread in the tester.

**Current STR-01 boundary:** v0.4.2's live Tickmill observer is not yet validated inside Strategy Tester. Its Tickmill company/server validation, connection/synchronisation gates and timer-driven collector should not be assumed to work unchanged in a tester agent. Use a separate no-trade historical-data coverage probe or tester-specific adapter; do not weaken the live observer's safeguards. No historical coverage probe or long-range tester strategy run has been performed yet.

The Strategy Tester is for historical replay/backtesting, not a complete durable multi-year tick archive. A persistent raw-tick archive requires a separate read-only CopyTicksRange downloader with bounded millisecond requests, completeness/error checks, checkpoint/resume, provenance and independent validation. The current v0.4.2 exporter is deliberately source-run-bound to an observer capture; do not repurpose it as a general multi-year downloader.

[MT5 Strategy Tester — Long-Horizon Historical Data and Strategy Testing Guide](https://github.com/Flux-web3/TickScalper/blob/feature/str01-v0.4.2-inputs-dropdown/src/STR1_v0.4.2/MT5_STRATEGY_TESTER_HISTORICAL_DATA_GUIDE.md)

References: [MQL5 Strategy Tester documentation](https://www.mql5.com/en/docs/runtime/testing) · [MQL5 tick-generation guide](https://www.mql5.com/en/book/automation/tester/tester_ticks) · [MQL5 broker tick-history depth analysis, 19 October 2026](https://www.mql5.com/en/articles/24562)

## Latest runtime evidence — 17 November 2026

[Full evidence review and source/export comparison](https://github.com/Flux-web3/TickScalper/blob/main/evidence/project-owner/compilation/v0.4.2%20test%20evidence/V0.4.2_EVIDENCE_REVIEW_2026-11-17.md)

- All three MetaEditor compiles: **PASS** — 0 errors and 0 warnings for observer EA, exporter and native-test script (screenshots 262–264).
- Native MT5 synthetic tests: **PASS** — 170 passed, 0 failed. This does not prove broker runtime or strategy performance.
- Tickmill LIVE preflight: **PASS for observed account identity** — Tickmill Ltd / Tickmill-Live / REAL / EURUSD on terminal build 6316. The Raw Live label is declared metadata, not an MT5-verified account product.
- Observer runtime: **VALID_COMPLETE** — one armed run; 3,496 raw rows, 3,465 callbacks, 758 feature rows; counters match, final flush complete, zero queue overflows/write failures/disconnects.
- Separate read-only smoke capture: **NOT SEPARATELY EVIDENCED**.
- Prescribed 45–60 minute capture: **NOT MET** — the only supplied run lasted 67:37.994 from arming, approximately 7:38 over the upper limit.
- CopyTicksRange export: **PASS for export completion** — COMPLETE, 14/14 chunks, 0 failed, 3,496 rows.
- Independent row-level reconciliation: **PASS for this exact capture** — a separate CSV comparison matched 3,496/3,496 records with zero identity, tick-field or ordinal mismatches. A reusable version-controlled validator is still absent and remains a repeatability follow-up.
- Data quality: **REVIEW REQUIRED due to tick-flag/value observations** — 69 BID and 1 ASK flag-without-change observations. The owner confirms this is a Tickmill Raw account and zero spread during the observed session is expected; all 3,496 zero-spread records are accepted as valid observations, not a collector fault. The source's DataQualityStatus() is driven by flag/value anomalies and unknown flags, not by spread. Review those 70 flag/value observations before enabling strategy signals. A zero spread does not remove applicable Raw commission, slippage or execution costs.
- EX5 hashes: **PARTIAL** — screenshot 266 shows SHA-256 calculations for all three binaries, but complete values are not yet present in the text manifest or independently recomputable from uploaded binaries.
- Tester distribution: **NOT APPROVED**.

The runtime logs and CSVs show the observer remained read-only. The LIVE symbol snapshot records terminal Auto Trading and MQL trade permission as false. Keep MT5 Algo Trading OFF and the EA's Allow Algo Trading checkbox unchecked. Do not distribute or execute this candidate for trading until the remaining gates are closed and the owner explicitly approves the exact source revision and binaries.
