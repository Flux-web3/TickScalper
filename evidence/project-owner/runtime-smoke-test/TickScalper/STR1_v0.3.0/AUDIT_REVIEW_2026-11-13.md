# STR-01 v0.3.0 Runtime Smoke-Test Evidence Review
**Review date:** 13 November 2026  
**Evidence folder:** `evidence/project-owner/runtime-smoke-test/TickScalper/STR1_v0.3.0/`  
**Repository:** [TickScalper](https://github.com/Flux-web3/TickScalper)  
**Review scope:** Uploaded screenshots and all CSV evidence present in this folder. Original CSVs were not edited.

## Executive decision

**The first controlled Exness DEMO smoke run passes the runtime-duration and logger-integrity checks on the evidence reviewed. Stage 1 as a whole is not yet accepted.**

The first run remained ARMED for **50m 06.812s**, stopped normally, and has all seven expected CSVs. Its file counters reconcile, and the reviewed data contains no malformed rows, invalid quotes, sequence gaps, backwards tick timestamps, queue overflow, or write failures.

The second run is a useful supplementary capture, but it remained ARMED for only **19m 06.903s**, below the 45–60-minute session target. It also records a startup history-synchronisation delay. The EA recovered, armed, recorded cleanly, and ended with `VALID_COMPLETE`.

**Do not start community distribution yet.** The required CopyTicksRange reconciliation has not been supplied, the full MT5 Experts log and MetaEditor build evidence are absent, and the compiled EX5/hash has not been included.

## Evidence inventory

- Three MetaEditor screenshots under `Compilation/`: the EA, CopyTicksRange exporter, and native test script each show **0 errors, 0 warnings**.
- One MT5 screenshot under `NativeTest/`: `STR1 NATIVE TESTS RESULT: passed=43 failed=0`, followed by `ALL PASSED`.
- Two complete seven-file runtime capture sets, one for each valid run.
- Four additional one-row `RUN_INVALID` event files from earlier setup attempts. They are retained and must not be mixed with either valid run.

The compile screenshots substantiate clean compilation counts, but they are screenshots rather than the full native compiler transcripts. The native-test screenshot substantiates the 43/0 result; it is not a substitute for a full Experts log.

## Run A — duration gate passed

**Run ID:** `20261113T050738_68A32D02`  
**Tester:** `TESTER-001`  
**Environment:** `EXNESS_DEMO`, Exness Technologies Ltd, `Exness-MT5Trial10`, DEMO, `EURUSDm`  
**Terminal build:** `6316`  
**Local capture:** 13 Nov 2026, 05:07:38–05:57:45 (UTC+1 Lagos)  
**ARMED duration:** 3,006.812 seconds = **50m 06.812s**  
**Stop:** `REASON_CLOSE`; final run status `VALID_COMPLETE`.

| File | Data rows |
|---|---:|
| run_events | 52 |
| raw_quotes | 665 |
| ontick_callbacks | 650 |
| feature_samples | 783 |
| poll_log | 3,659 |
| symbol_snapshot | 70 |
| run_summary | 1 |

Checks:
- All seven files share one run identity and parse with the expected column counts; no malformed rows were found.
- Raw quote sequence is contiguous from 1 to 665; tick timestamps do not move backwards.
- All raw rows are marked `OK`; Bid/Ask values are valid and the recorded spread arithmetic reconciles.
- The 3,657 ARMED polls are clean. The 665 ARMED-phase newly accepted records reconcile exactly to the 665 raw rows. One separate warm-up seed record is pre-arm context and is correctly excluded from the capture file.
- Callback sequence is contiguous; all 650 callbacks are in ARMED state with valid snapshots.
- All 70 symbol-snapshot rows report available data and zero retrieval errors.
- Queue overflow = 0; write failures = 0; field mismatches = 0; accepted/written counters match; final flush is complete.
- No CopyTicks sync errors, collector faults, or invalid quotes appear in the feature rows.
- No quality-candidate rows were emitted in this session.

This run satisfies the required 45–60-minute runtime smoke-test duration.

## Run B — valid supplementary capture, duration target not met

**Run ID:** `20261113T083231_7C0A52F2`  
**Tester:** `TESTER-001`  
**Environment:** `EXNESS_DEMO`, Exness Technologies Ltd, `Exness-MT5Trial10`, DEMO, `EURUSDm`  
**Terminal build:** `6316`  
**Local capture:** 13 Nov 2026, 08:32:31–08:52:21 (UTC+1 Lagos)  
**ARMED at:** 08:33:14  
**ARMED duration:** 1,146.903 seconds = **19m 06.903s**  
**Stop:** `REASON_REMOVE`; final run status `VALID_COMPLETE`.

| File | Data rows |
|---|---:|
| run_events | 21 |
| raw_quotes | 471 |
| ontick_callbacks | 358 |
| feature_samples | 303 |
| poll_log | 1,546 |
| symbol_snapshot | 70 |
| run_summary | 1 |

Checks:
- All seven files parse with expected columns; no malformed rows were found.
- Raw sequence is contiguous from 1 to 471; tick timestamps are monotonic; all raw rows validate; spread arithmetic reconciles.
- The 1,503 ARMED polls are clean. The 471 ARMED-phase newly accepted records reconcile exactly to the 471 raw rows. The separate warm-up seed is excluded from the measured capture.
- All callbacks are sequenced and recorded in ARMED state with valid snapshots.
- Queue overflow = 0; write failures = 0; field mismatches = 0; accepted/written counters match; final flush is complete.
- There are **41** `ERR_HISTORY_TIMEOUT (4403)` results in the initial `WARMUP_LATEST` phase. Those attempts were recorded as `HOLD`; the warm-up subsequently completed cleanly, the EA reached ARMED, and all 1,503 ARMED polls were clean. There were no CopyTicks sync errors, collector faults, or invalid quotes in the feature rows.
- The run summary is `VALID_COMPLETE`, but the session is too short to count as a 45–60-minute capture.

The 4403 code is MetaQuotes' history-synchronisation timeout; the CopyTicksRange documentation says the synchronisation wait expired and the function returned the data it had. The EA's hold-until-clean warm-up behaviour is visible in this run. Reference: [MetaQuotes CopyTicksRange documentation](https://www.mql5.com/en/docs/series/copyticksrange).

### Session-label correction and timing nuance

The submitted snapshot records `session_label_declared=ASIA_QUIET`. The project owner clarifies that this second run was intended to represent the London-window test; that clarification is recorded here without altering the original CSV.

There is a timing distinction worth preserving: on **13 November 2026**, conventional London forex hours were 08:00–17:00 UK/GMT, which converts to **09:00–18:00 Lagos/WAT** in the UK winter period. This run began at 08:32 WAT and stopped at 08:52 WAT, so it ended before the conventional 09:00 WAT London open. It is therefore safer to annotate this particular sample as **pre-London / late-Asia transition** rather than count it as a post-open London session. Sources: [IG UK session hours](https://www.ig.com/uk/trading-strategies/when-is-the-forex-market-open-and-when-should-you-trading-in-the-191106) and [Nigeria/WAT session conversion](https://lhfx.com/learn/forex-trading-sessions-nigeria-wat-times).

The captured input value remains `ASIA_QUIET`; do not edit the original snapshot. Any corrected interpretation must be an external metadata annotation.

### Startup observation

At `SESSION_START`, the symbol snapshot records `terminal_connected=false`; `TimeCurrent()` was 04:26:36 while the PC-derived server-time estimate was 07:32:31. At `CAPTURE_ARMED` 43 seconds later, the server time had advanced to 07:33:14 and the EA had completed warm-up. The 41 initial 4403 results are consistent with a transient startup/history-sync problem, but the evidence does not identify the exact terminal reconnect event. Treat it as a startup observation, not as a post-ARMED collector failure.

## Cross-run observations

- Both runs identify the same Exness DEMO server, EURUSDm symbol, tester ID, build ID, schema version and terminal build.
- The captured spread is **8.000 trade ticks (0.00008 price units)** in all 1,136 accepted raw rows. The symbol snapshot reports `spread_float_flag=1` and 8 reported spread points. This proves only what was observed in these rows; it does not prove the broker spread is fixed.
- The observed raw-record rates are approximately 13.3 records/minute in Run A and 24.6 records/minute in Run B. This is sparse enough to warrant the planned history reconciliation and further session sampling; it is not, by itself, proof of a broker-feed defect or synthetic pricing.
- Run B contains four rows marked `QUALITY_CANDIDATE_EDGE_NOT_MODELLED`. These are observer telemetry labels, **not trades, validated signals, or evidence of a trading edge**.
- The earlier `RUN_INVALID` attempts are properly separate: two were rejected for `SERVER_NOT_PINNED`, one for `SERVER_MISMATCH`, and one for `TESTER_ID_MISSING_OR_INVALID`. Preserve them as guard-test evidence; do not combine them with the valid run files.

## Remaining acceptance work

1. **CopyTicksRange reconciliation — pending.** The exporter compiled cleanly, but no exporter output is present in this evidence folder. Export the exact armed intervals for the two run IDs and compare timestamps, same-millisecond ordering, flags, duplicates and missing records against each raw quote file. This compares against MT5's available history; it is not an independent exchange feed.
2. **Full MT5 Experts log — pending.** Upload the unedited Experts log covering each runtime start, ARMED transition, heartbeats and normal stop. The event CSVs are useful structured evidence but are not the complete terminal log.
3. **Compiler/build provenance — partial.** The three compile screenshots show 0/0; the runtime records MT5 build 6316. Record the MetaEditor/compiler build and retain full compile transcripts.
4. **Binary provenance — pending.** The compiled EX5 and its SHA-256 are absent. Preserve the exact compiled file and record its hash against build ID `STR1_OBSERVER_0.3.0`; do not substitute another build's EX5.
5. **Market-window coverage — pending.** Run B is under length and pre-London by the conventional clock. A 45–60-minute capture that actually crosses/occurs after the London open is still needed to count a London sample.

Until these are closed and the project-side validator/history reconciliation report no unresolved failures, the overall Stage 1 data-reality gate remains **PENDING** and community distribution remains on hold.

## Safety confirmation

Both valid runs are Exness DEMO on EURUSDm. This is an observer-only build. Keep MT5 Algo Trading OFF and “Allow Algo Trading” unchecked; no live account or manual trade is part of this round.
