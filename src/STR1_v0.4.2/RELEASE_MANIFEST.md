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

## Release state

- Static source audit: PASS (13 files; 45/45 custom functions; 113/113 EA globals; 21/21 tests invoked; 170 source assertions; 10/10 CSV widths; 30 input comments, maximum 61 characters)
- MetaEditor compile: NOT RUN
- Native MT5 tests: NOT RUN
- Tickmill profile preflight: NOT RUN
- Observer runtime and CopyTicksRange export: NOT RUN
- Independent source-vs-export validator: BLOCKED (validator not present in candidate/base tree; exporter COMPLETE is not reconciliation PASS)
- EX5 binaries and SHA-256: NOT AVAILABLE
- Tester distribution: NOT APPROVED

Never distribute this candidate until all open release gates pass and the owner explicitly approves the exact compiled binaries.
