# STR-01 Observer v0.4.2 — Tickmill DEMO/LIVE read-only observer

**Build ID:** `STR1_OBSERVER_0.4.2_TICKMILL_READONLY`  
**Branch:** `feature/str01-v0.4.2-inputs-dropdown`  
**Source revision statically audited:** `ad6e26c1ba1be38512d056a91b272b95c9ec1180`  
**Status:** Static audit PASS; MetaEditor compile, native MT5 execution and Tickmill runtime NOT RUN  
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

## Release gates

- MetaEditor compile of observer EA, exporter and native-test script: **NOT RUN**. Each must show 0 errors and 0 warnings.
- Native MT5 synthetic tests: **NOT RUN**. Required result is 170 passed, 0 failed.
- Tickmill LIVE preflight and read-only smoke capture: **NOT RUN**.
- Optional Tickmill DEMO preflight/capture: **NOT RUN**.
- 45–60 minute ARMED collection and CopyTicksRange export: **NOT RUN**.
- Independent source-vs-export bundle validation: **BLOCKED — validator not present in the candidate/base tree; do not treat exporter `COMPLETE` as reconciliation PASS.**
- v0.4.2 EX5 SHA-256 provenance: **NOT AVAILABLE**.
- Tester distribution: **NOT APPROVED**.

Do not install or distribute this candidate until its own compile, native-test, account preflight, binary hash and owner release gates pass. Keep MT5 Algo Trading OFF and the EA's Allow Algo Trading checkbox unchecked.
