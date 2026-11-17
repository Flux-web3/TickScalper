# STR-01 v0.4.2 release manifest — candidate only

- Build ID: `STR1_OBSERVER_0.4.2_TICKMILL_READONLY`
- Schema: `STR1_SCHEMA_4.2`
- Branch: `feature/str01-v0.4.2-inputs-dropdown`
- Source tree: `src/STR1_v0.4.2/MQL5/`
- Source revision statically audited: `ad6e26c1ba1be38512d056a91b272b95c9ec1180`
- Parent/source baseline: v0.4.1 source revision `1eaf63e0bf47e73e53c6a979626c7ea71fee5d51`
- Output folder: `MQL5/Files/TickScalper/STR1_v0.4.2_Tickmill_ReadOnly`
- Supported profiles: TICKMILL_LIVE (primary data collection) and TICKMILL_DEMO (optional separately labelled data collection)
- Instrument scope: EURUSD family
- Mode: read-only; no order/position operations
- Account Company: auto-read and Tickmill-token checked
- Account Server: dropdown selection validated against actual MT5 account server
- Account Label: dropdown (Raw Demo / Raw Live / Classic Demo / Classic Live); DEMO/LIVE component validated against Broker Profile, Raw/Classic is declared metadata

## MT5 Strategy Tester for long-term historical testing

MT5 Strategy Tester is recommended as the project's native historical replay/backtesting environment for month- and year-long research. For tick-driven scalping, final validation must use **Every tick based on real ticks** and a separate audit of the tester Journal for absent, discarded or generated tick minutes. Missing or rejected real ticks may be replaced with generated ticks from M1 bars; History Quality alone is not a sufficient measure of accepted real-tick coverage. Use M1 OHLC/Open prices only for coarse screening of bar-driven strategies.

The current v0.4.2 live observer is not yet validated inside Strategy Tester. It has Tickmill company/server, terminal connection/synchronisation and timer-driven collection assumptions. Historical testing should use a separate no-trade coverage probe or tester-specific adapter; do not weaken the live observer's safeguards. No long-range tester run has yet been performed.

The Strategy Tester is for historical replay/backtesting, not a complete durable multi-year tick archive. If the project needs a persistent raw-tick archive, build a separate read-only CopyTicksRange downloader with bounded millisecond requests, checkpoint/resume, completeness/error checks, provenance and independent validation. The current `STR1_CopyTicksRange_Export` remains bound to a matching observer capture and is not a general long-range downloader.

See [MT5 Strategy Tester — Long-Horizon Historical Data and Strategy Testing Guide](https://github.com/Flux-web3/TickScalper/blob/feature/str01-v0.4.2-inputs-dropdown/src/STR1_v0.4.2/MT5_STRATEGY_TESTER_HISTORICAL_DATA_GUIDE.md) for the workflow, tick-coverage audit, cost treatment, time/session caveats and acceptance checklist. Official references: [MQL5 Strategy Tester](https://www.mql5.com/en/docs/runtime/testing), [MQL5 tick-generation guide](https://www.mql5.com/en/book/automation/tester/tester_ticks), and [MQL5 broker tick-history depth analysis (19 October 2026)](https://www.mql5.com/en/articles/24562).

## Release state — evidence reviewed 17 November 2026

- Static source audit: **PASS** (13 files; 45/45 custom functions; 113/113 EA globals; 21/21 tests invoked; 170 source assertions; 10/10 CSV widths; 30 input comments, maximum 61 characters).
- Source/package consistency: **PASS** — all 13 MQL5 source/include blob hashes are identical between audited source revision ad6e26c1ba1be38512d056a91b272b95c9ec1180 and package snapshot 5b1dc53b6e84e91a85f6404fdd40bfbe6b95624a.
- Latest PR documentation snapshot: **PASS** — the same 13 MQL5 source/include blob hashes were rechecked at documentation commit 39b98bb7aa87a74b10b1eab9d80813584cf54ee8; all match the statically audited source revision. This commit adds documentation only.
- MetaEditor compile: **PASS** — observer EA, CopyTicksRange exporter and native-test script each compiled with 0 errors and 0 warnings (screenshots 262–264). Terminal build 6316 is recorded; exact MetaEditor build is not explicit in the screenshots.
- Native MT5 tests: **PASS** — 170 passed, 0 failed. Synthetic tests only; not broker runtime or strategy validation.
- Tickmill LIVE account preflight: **PASS for observed identity** — company Tickmill Ltd, server Tickmill-Live, mode REAL, symbol EURUSD, terminal build 6316. Raw Live is a declared account label, not independently verified by MT5.
- Observer runtime: **VALID_COMPLETE** — one run, 67:37.994 from CAPTURE_ARMED; 3,496 raw rows, 3,465 callbacks, 758 feature rows, 7,524 polls, 70 events; counters match, final flush complete, no overflow/write failures/disconnects.
- Separate smoke capture: **NOT SEPARATELY EVIDENCED**.
- Prescribed 45–60 minute capture: **NOT MET** — the supplied 67:37.994 run exceeds the upper bound by approximately 7:38.
- CopyTicksRange export: **PASS for export completion** — COMPLETE, 14 chunks, 0 failed, 3,496 rows, 14 API calls.
- Independent row-level source/export comparison: **PASS for this exact run** — 3,496/3,496 records matched; 0 identity, tick-field or millisecond-ordinal mismatches. All 14 chunk ranges are contiguous and all copied/written counts reconcile. This comparison was performed separately during the evidence review.
- Reusable version-controlled validator: **OPEN** — no validator exists under audit/reconciliation; the above is a per-capture review result, not a committed reusable tool.
- Data quality: **REVIEW REQUIRED due to tick-flag/value observations** — 69 BID and 1 ASK flag-without-change observations. The owner confirms this is a Tickmill Raw account and zero spread during the observed session is expected; all 3,496 zero-spread records are accepted as valid observations, not a collector fault. Source code DataQualityStatus() is triggered by tick-flag/value mismatches or unknown flags, not by spread. Review the 70 flag/value observations before enabling strategy signals. A zero spread does not remove applicable Raw commission, slippage or execution costs.
- EX5 SHA-256: **PARTIAL** — Screenshot 266 shows hash calculation for all three intended EX5 files, but exact 64-character values are not yet recorded in clean text and binaries were not uploaded for independent re-hashing.
- Tester distribution: **NOT APPROVED**.

[Full evidence review](https://github.com/Flux-web3/TickScalper/blob/main/evidence/project-owner/compilation/v0.4.2%20test%20evidence/V0.4.2_EVIDENCE_REVIEW_2026-11-17.md)

Never distribute or trade this candidate until the outstanding smoke/duration, tick-flag review, reusable validation and binary-hash provenance gates are closed and the owner explicitly approves the exact compiled binaries. Keep MT5 Algo Trading OFF and the EA's Allow Algo Trading checkbox unchecked.
