# STR-01 v0.3.0 R2 — current testing protocol

**Effective date:** 13 November 2026  
**Round:** Exness DEMO only  
**Instrument:** EURUSD  
**Observer mode:** read-only

## Current scope

Use an Exness Standard MT5 DEMO account and the guarded `EXNESS_DEMO` profile only. Tickmill is deferred. Do not select `TICKMILL_DEMO`, test a real account, switch instruments, place manual trades or enable automated trading.

The EA must remain an observer. Keep the MT5 Algo Trading toolbar control OFF and leave “Allow Algo Trading” unchecked in the EA's Common tab.

## Gate status

1. **Compile — screenshot verified.** Three MetaEditor screenshots in the owner evidence folder show 0 errors and 0 warnings for the EA, CopyTicksRange exporter and native-test script. Full native compiler transcripts and the MetaEditor/compiler build number are still missing.
2. **Native tests — screenshot verified.** The MT5 Experts screenshot shows `STR1 NATIVE TESTS RESULT: passed=43 failed=0` and `ALL PASSED`. The full Experts log from the test is still missing.
3. **Runtime duration subgate — PASS for Run A.** Run A (`20261113T050738_68A32D02`) reached `ARMED` for 50m 06.812s, stopped normally and produced all seven CSVs. Its schema, sequence, poll-to-raw counts, counters, queue and final-flush checks pass on the uploaded data.
4. **Full raw-data integrity — PENDING.** The raw quote files contain **54 rows** where MQL5 tick flags do not reconcile to visible Bid/Ask changes at the exported six-decimal precision. Exact-interval `CopyTicksRange()` reconciliation and source/serialization verification are required before the raw logger is certified.
5. **Supplementary Run B.** Run B (`20261113T083231_7C0A52F2`) reached `ARMED` for 19m 06.903s and ended `VALID_COMPLETE`. It is useful supplementary evidence but does not meet the 45–60-minute session duration target. Its 41 initial history-timeout attempts occurred during warm-up; all 1,503 ARMED polls were clean.
6. **Community pilot — BLOCKED.** Do not distribute v0.3 to external testers until CopyTicksRange reconciliation, the 54-row flag/value issue, source/binary provenance and the remaining acceptance items are closed.
7. **Aggregate collection target after approval:** at least five Exness DEMO sessions over at least three trading days and at least three declared market windows. This is a collective target, not five sessions per person.

The 43/0 native-test result and 0/0 compile results are screenshot-supported, not full-log verified. The terminal build recorded by both runtime CSV sets is 6316; the MetaEditor/compiler build is not yet recorded.

## Run B session-label clarification

The project owner identifies Run B as the **intended London-window test**. Preserve both the original captured metadata (`session_label_declared=ASIA_QUIET`) and the owner correction (`owner_declared_session=LONDON`). Do not modify the original CSV. Correct the next preset/input to `LONDON` and record the session convention explicitly.

Run B's logged local interval is 08:32:31–08:52:21 Lagos/WAT, equivalent to 07:32:31–07:52:21 GMT on 13 November 2026. It falls inside the commonly used ICT London Kill Zone (02:00–05:00 New York time, or 07:00–10:00 GMT / 08:00–11:00 WAT on this date after U.S. daylight saving ended on 1 November). It is also before the conventional 08:00 UK/GMT London spot-FX open (09:00 WAT) and overlaps the late Tokyo trading window. Thus the owner-declared LONDON label is valid if the intended convention is the ICT London Kill Zone; the original EA input remains mismatched as `ASIA_QUIET`. Run B is still too short at 19m 06.903s after ARMED and cannot satisfy the 45–60-minute session target. For the next run, set `InpSessionLabel=LONDON`, record the chosen convention, and capture for 45–60 minutes after ARMED within it: 08:00–11:00 WAT for the ICT London Kill Zone, or from 09:00 WAT for conventional post-open London spot hours. References: [ICT Kill Zone times](https://www.ictkillzone.com/ict-kill-zones), [U.S. Naval Observatory 2026 DST dates](https://aa.usno.navy.mil/calculated/daylightsaving?submit=Get+Data&year=2026), and [IG UK forex session hours](https://www.ig.com/uk/trading-strategies/when-is-the-forex-market-open-and-when-should-you-trading-in-the-191106).

## Per-tester requirements

Each tester must use their own Exness Standard MT5 DEMO account and desktop MT5 installation. Assign a unique pseudonymous Tester ID and use it consistently across that tester's submissions. Each capture has its own EA-generated run ID.

For every capture:
- Broker profile: `EXNESS_DEMO`.
- Instrument: EURUSD; record the exact chart symbol including suffix.
- Capture duration: 45–60 minutes after the EA reaches `ARMED`.
- Record exact server, owner-declared market-window label, local timezone label and whether Windows automatic clock synchronisation was confirmed ON.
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
- MT5 and MetaEditor/compiler build numbers.
- Full Experts output containing the 43-pass native test result.
- Exact-interval CopyTicksRange exports and reconciliation reports for both valid runs.
- Exact v0.3 source tree, the EX5 used for these runs and its SHA-256/build provenance.
- Subsequent validator output, hashes and findings.

## Acceptance principles

- A session is not accepted merely because files exist or its run summary says `VALID_COMPLETE`.
- A qualifying session must reach `CAPTURE_ARMED`, capture for 45–60 minutes, end with a normal `SESSION_STOP`, and have internally consistent counters and file evidence.
- Validation outcomes must distinguish PASS, INCOMPLETE and FAIL. Missing evidence is not PASS.
- Raw tick flags must reconcile with the corresponding raw tick values and symbol precision. The current 54-row flag/visible-price discrepancy must be resolved before data-integrity approval.
- Same-millisecond ordering and duplicate preservation were not exercised by the two current live captures because neither contains repeated `tick_time_msc` values. Keep that edge case open pending suitable history/native test coverage.
- A CopyTicksRange reconciliation applies only to the selected symbol, time interval, mode and terminal history available during that check. It does not establish that the broker supplied every market event or constitute an independent exchange feed.
- Exness and any future broker comparison must remain separate datasets. Tickmill requires a separate future decision and test round.

## Evidence location

The owner evidence review and exact CopyTicksRange ranges are in:
- [AUDIT_REVIEW_2026-11-13.md](../evidence/project-owner/runtime-smoke-test/TickScalper/STR1_v0.3.0/AUDIT_REVIEW_2026-11-13.md)
- [INDEPENDENT_RECHECK_2026-11-13.md](../evidence/project-owner/runtime-smoke-test/TickScalper/STR1_v0.3.0/INDEPENDENT_RECHECK_2026-11-13.md)

Preserve all original evidence; add reconciliation outputs as separate files rather than overwriting capture CSVs.
