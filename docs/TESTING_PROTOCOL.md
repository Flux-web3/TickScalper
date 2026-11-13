# STR-01 v0.3.0 R2 — current testing protocol

**Effective date:** 13 November 2026  
**Round:** Exness DEMO only  
**Instrument:** EURUSD  
**Observer mode:** read-only

## Current scope

Use an Exness Standard MT5 DEMO account and the guarded `EXNESS_DEMO` profile only. Tickmill is deferred. Do not select `TICKMILL_DEMO`, test a real account, switch instruments, place manual trades or enable automated trading.

The EA must remain an observer. Keep the MT5 Algo Trading toolbar control OFF and leave “Allow Algo Trading” unchecked in the EA's Common tab.

## Gate status

1. **Compile:** project owner reports all three programs compiled with 0 errors and 0 warnings.
2. **Native tests:** project owner reports `STR1 NATIVE TESTS RESULT: passed=43 failed=0`.
3. **Runtime smoke test:** still pending. The observer must reach `ARMED`, capture for 45–60 minutes, stop normally and produce all seven original CSV files.
4. **Community pilot:** only after the first controlled Exness runtime capture passes, invite 2–3 trusted testers.
5. **Aggregate collection target:** at least five Exness DEMO sessions across at least three trading days and at least three declared market windows. This is a collective target, not five sessions per person.

The compile and native-test results remain “reported” until their complete logs and platform build numbers are committed and reviewed.

## Per-tester requirements

Each tester must use their own Exness Standard MT5 DEMO account and desktop MT5 installation. Assign a unique pseudonymous Tester ID and use it consistently across that tester's submissions. Each capture has its own EA-generated run ID.

For every capture:
- Broker profile: `EXNESS_DEMO`.
- Instrument: EURUSD; record the exact chart symbol including suffix.
- Capture duration: 45–60 minutes after the EA reaches `ARMED`.
- Record exact server, market-window label, local timezone label and whether Windows automatic clock synchronisation was confirmed ON.
- Keep Algo Trading OFF and do not place manual trades.
- Preserve all original files.

## Seven expected CSV files

Each run should produce these seven original files, sharing the same run ID:

1. `_run_events.csv`
2. `_raw_quotes.csv`
3. `_ontick_callbacks.csv`
4. `_feature_samples.csv`
5. `_poll_log.csv`
6. `_symbol_snapshot.csv`
7. `_run_summary.csv`

If any file is absent, upload the files that exist and state which expected file is missing. Never create a substitute or silently discard an invalid/interrupted session.

## Evidence required

Per tester/run:
- Seven original CSVs.
- Full MT5 Experts log covering the run and its normal stop or failure.
- Completed [session metadata template](../evidence/_TEMPLATE/session-metadata.md).
- Any relevant screenshots, with account numbers and personal information redacted.

Project-owner evidence:
- Full MetaEditor compile transcripts for the EA, exporter and native test script.
- MT5 and MetaEditor build numbers.
- Full Experts output containing the 43-pass native test result.
- Subsequent smoke-test logs, validator output, reconciliation output, hashes and findings.

## Acceptance principles

- A session is not accepted merely because files exist.
- A valid run must start after `CAPTURE_ARMED`, end with a normal `SESSION_STOP`, and have internally consistent counters and file evidence.
- Validation outcomes must distinguish PASS, INCOMPLETE and FAIL. Missing evidence is not PASS.
- A CopyTicksRange reconciliation applies only to the selected symbol, time interval, mode and terminal history available during that check. It does not establish that the broker supplied every market event or constitute an independent exchange feed.
- Exness and any future broker comparison must remain separate datasets. Tickmill requires a separate future decision and test round.
