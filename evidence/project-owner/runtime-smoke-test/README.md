# Controlled Exness DEMO runtime smoke test

## Current evidence status — 13 November 2026

The latest owner upload is commit [5738455](https://github.com/Flux-web3/TickScalper/commit/5738455ac91db6cddf0883fcf1fc45be42bea764).

### Existing runtime captures

- **Run A — `20261113T050738_68A32D02`:** reached `ARMED`, captured for **50m 06.812s**, stopped normally with `VALID_COMPLETE`, and includes all seven expected CSVs. Duration and basic logger/counter checks pass.
- **Run B — `20261113T083231_7C0A52F2`:** reached `ARMED`, captured for **19m 06.903s**, and ended `VALID_COMPLETE`. It is supplementary and does not meet the 45–60-minute duration target.
- The owner identifies Run B as the intended London-window test, not an Asian-session test. Its captured input still says `ASIA_QUIET`; preserve the original CSV. The timestamp falls in the ICT London Kill Zone but before the conventional 08:00 GMT London spot open. Keep the session convention explicit.
- The raw-quote review found **54 flag/visible-price discrepancies**: 42 in Run A and 12 in Run B, excluding each run's first row. Exact CopyTicksRange reconciliation remains required.
- Run B recorded 41 startup `ERR_HISTORY_TIMEOUT (4403)` warm-up polls marked HOLD, then recovered and recorded 1,503 clean ARMED polls.

### New files received in the latest upload

- `Screenshot (248).png` shows the CopyTicksRange exporter Inputs screen. The broker profile and server are correct. The tester ID shown needs to be entered as the exact captured value `TESTER-001` (uppercase); the run ID, symbol, interval and output ID are still to be supplied for each export.
- `Screenshot (249).png`, `Screenshot (250).png` and `Screenshot (251).png` show 0 errors and 0 warnings for the EA, exporter and native-test source.
- `STR1_Original_Build_2026-11-13/` now contains the EA source and EX5, exporter source and EX5, native-test source and EX5, and the complete Include support tree. Binary SHA-256 verification is still pending.
- The complete MT5 Experts/Journal logs are not yet uploaded. The owner plans to collect these after the currently running one-hour session.
- A qualifying new 45–60-minute London capture is not yet uploaded.

### Task 1 — CopyTicksRange exports now in progress

The exporter source was reviewed. It uses `COPY_TICKS_INFO`, writes three files per run, and does not contain trade-execution calls. It can run alongside the one EA on the same chart; do not change the chart symbol/timeframe or close MT5 during export.

Use `EURUSDm`, Exness DEMO, server `Exness-MT5Trial10`, tester ID `TESTER-001`. Keep chunking inputs at their defaults: 300 seconds, 150000 ticks, 3 retries, 300 ms retry sleep.

**Run A**
- Source run ID: `20261113T050738_68A32D02`
- `InpFromMsc=1794542858000`
- `InpToMsc=1794545864000`
- Output ID: `RUN_A_20261113`

**Run B**
- Source run ID: `20261113T083231_7C0A52F2`
- `InpFromMsc=1794555194000`
- `InpToMsc=1794556341000`
- Output ID: `RUN_B_20261113`

Each run creates `_ticks.csv`, `_chunks.csv` and `_summary.csv` under `MQL5/Files/TickScalper/STR1_v0.3.0/export`. Expect six CSVs across both runs. An exporter status of `COMPLETE` means only that file export finished; the reconciliation result is decided separately.

### Remaining acceptance work

1. Finish both Task 1 exports and upload all six original CSVs. Review the exporter summary and chunk logs; stop if an export is `INCOMPLETE` or an error is shown.
2. After the current one-hour observer session finishes, copy and upload the complete Experts and Journal log files for 13 November 2026.
3. Preserve and hash the exact source/EX5 set; record the MetaEditor/compiler build number and retain full compiler transcripts. The new 0/0 screenshots are evidence, but not full transcripts/build provenance.
4. Reconcile timestamps, ordering, flags, duplicates and missing records against both raw quote CSVs. Specifically resolve the **54** flag/visible-price discrepancies.
5. Only after the export reconciliation and source review, run a 45–60-minute London capture using the approved build and `InpSessionLabel=LONDON`. Keep the agreed London convention explicit.
6. Keep MT5 Algo Trading OFF and “Allow Algo Trading” unchecked. STR-01 remains an observer-only DEMO test.

## Gate decision

**Stage 1 remains PENDING. Community distribution remains on hold.**

A run summary of `VALID_COMPLETE` or an exporter summary of `COMPLETE` is not the final data-integrity PASS.

## Privacy

Screenshots 247 and 248 visibly show the MT5 demo-account login identifier in the terminal title bar. Keep the repository private and do not share these originals externally. Make redacted copies before any wider distribution. Never upload passwords or other account credentials.

See `TickScalper/STR1_v0.3.0/AUDIT_REVIEW_2026-11-13.md`, `INDEPENDENT_RECHECK_2026-11-13.md` and [SOURCE_AND_RUNTIME_FOLLOWUP_2026-11-13.md](https://github.com/Flux-web3/TickScalper/blob/main/evidence/project-owner/runtime-smoke-test/TickScalper/STR1_v0.3.0/SOURCE_AND_RUNTIME_FOLLOWUP_2026-11-13.md) for detailed analysis.
