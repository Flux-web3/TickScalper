# STR-01 Observer v0.4.2 — Tickmill DEMO/LIVE read-only observer

**Build ID:** `STR1_OBSERVER_0.4.2_TICKMILL_READONLY`  
**Branch:** `feature/str01-v0.4.2-inputs-dropdown`  
**Source revision statically audited:** `ad6e26c1ba1be38512d056a91b272b95c9ec1180`  
**Status:** Static audit PASS; 17 Nov evidence: all three MetaEditor compiles PASS (0 errors/0 warnings), native synthetic tests PASS (170/0), Tickmill LIVE observer run VALID_COMPLETE, and 3,496/3,496 source/export tick rows independently matched. Data quality REVIEW_REQUIRED; separate smoke run missing; only long capture is 67:37.994 (outside 45–60 min); EX5 hash text record incomplete; tester release NOT APPROVED  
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
- Data quality: **REVIEW REQUIRED** — every one of 3,496 records has zero spread; 69 BID and 1 ASK flag-without-change observations. Do not use this sample for spread/cost or profitability research until investigated.
- EX5 hashes: **PARTIAL** — screenshot 266 shows SHA-256 calculations for all three binaries, but complete values are not yet present in the text manifest or independently recomputable from uploaded binaries.
- Tester distribution: **NOT APPROVED**.

The runtime logs and CSVs show the observer remained read-only. The LIVE symbol snapshot records terminal Auto Trading and MQL trade permission as false. Keep MT5 Algo Trading OFF and the EA's Allow Algo Trading checkbox unchecked. Do not distribute or execute this candidate for trading until the remaining gates are closed and the owner explicitly approves the exact source revision and binaries.
