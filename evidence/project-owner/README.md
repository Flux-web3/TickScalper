# Project-owner evidence

Keep project-owner platform results separate from community tester runs.

- `compilation/` — location reserved for the three full MetaEditor compile transcripts and MT5/MetaEditor build numbers. These full transcripts are **not yet uploaded**.
- `native-tests/` — location reserved for the exact `STR1_NativeTests` terminal output and full Experts log. The full log is **not yet uploaded**.
- `runtime-smoke-test/TickScalper/STR1_v0.3.0/` — uploaded evidence: three compilation screenshots, one native-test screenshot, two seven-file Exness DEMO runs and four rejected setup-attempt event files.

Current screenshot-supported status (13 November 2026): MetaEditor screenshots show 0 errors and 0 warnings for the EA, exporter and native-test script; the native-test screenshot shows `passed=43 failed=0`. Run A reached ARMED for 50m 06.812s. Its basic file/schema/sequence/poll/counter/queue checks pass. Full raw-data integrity remains pending because 54 tick-flag/visible-price discrepancies require exact-interval CopyTicksRange reconciliation. Run B is a valid 19m 06.903s supplementary capture.

Do not treat screenshots as replacements for full compile transcripts or full Experts logs.
