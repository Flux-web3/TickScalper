# STR-01 v0.3.0 Runtime Smoke-Test Evidence Review
**Review date:** 13 November 2026  
**Evidence folder:** `evidence/project-owner/runtime-smoke-test/TickScalper/STR1_v0.3.0/`  
**Repository:** [TickScalper](https://github.com/Flux-web3/TickScalper)  
**Review scope:** Uploaded screenshots and all CSV evidence present in this folder. Original CSVs were not edited.

## Executive decision

**The first controlled Exness DEMO smoke run passes the required 45–60-minute duration check and the basic capture/queue/counter checks. Full logger integrity is NOT YET CERTIFIED because a deeper comparison found raw tick-flag values that do not reconcile to the displayed Bid/Ask changes. Stage 1 as a whole remains PENDING.**

The first run remained ARMED for **50m 06.812s**, stopped normally, and has all seven expected CSVs. Its file counters reconcile, and the reviewed data contains no malformed rows, invalid quotes, sequence gaps, backwards tick timestamps, queue overflow, or write failures. However, the `flags` column needs independent verification against `CopyTicksRange()` and source formatting before we certify the raw stream.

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

The project owner clarifies that this was intended as the **London-session test**, not an Asian/quiet-hours test. Preserve the owner's declared label as `LONDON` in the external session record; do not alter the original CSV, whose `session_label_declared` input still says `ASIA_QUIET`. This is a preset/metadata mismatch and should be corrected for the next run.

Clock and session-convention qualification: the logged PC local interval is 08:32:31–08:52:21 Lagos (UTC+1), equivalent to 07:32:31–07:52:21 GMT. The UK had returned to GMT on 25 October 2026. Under the conventional London spot-FX open of 08:00 UK/GMT (09:00 Lagos/WAT), this is pre-open. However, the owner's London classification is also consistent with the commonly used ICT London Kill Zone of 02:00–05:00 New York time. U.S. daylight saving ended on 1 November 2026, so on the test date that window mapped to 07:00–10:00 GMT / 08:00–11:00 Lagos WAT. Run B falls inside it. Record this as `owner_declared_session=LONDON`, `session_convention=ICT_LONDON_KILLZONE` if that is the owner's intended convention, and `captured_input_session=ASIA_QUIET` for the original preset value. The time also overlaps the late Tokyo trading window; it is not a conventional post-open London spot-session sample. Do not alter the original CSV. Correct the next preset to `LONDON` and capture 45–60 minutes after ARMED within the declared window. For conventional London spot hours, start at or after 09:00 WAT; for the ICT London Kill Zone on this date, use 08:00–11:00 WAT. Run B remains supplementary only because it lasted 19m 06.903s after ARMED. Sources: [IG UK forex session hours](https://www.ig.com/uk/trading-strategies/when-is-the-forex-market-open-and-when-should-you-trading-in-the-191106), [ICT Kill Zone times](https://www.ictkillzone.com/ict-kill-zones), [U.S. Naval Observatory 2026 DST dates](https://aa.usno.navy.mil/calculated/daylightsaving?submit=Get+Data&year=2026), and [UK clock changes](https://www.gov.uk/when-do-the-clocks-change).

### Startup observation

At `SESSION_START`, the symbol snapshot records `terminal_connected=false`; `TimeCurrent()` was 04:26:36 while the PC-derived server-time estimate was 07:32:31. At `CAPTURE_ARMED` 43 seconds later, the server time had advanced to 07:33:14 and the EA had completed warm-up. The 41 initial 4403 results are consistent with a transient startup/history-sync problem, but the evidence does not identify the exact terminal reconnect event. Treat it as a startup observation, not as a post-ARMED collector failure.

## Cross-run observations

- Both runs identify the same Exness DEMO server, EURUSDm symbol, tester ID, build ID, schema version and terminal build.
- The captured spread is **8.000 trade ticks (0.00008 price units)** in all 1,136 accepted raw rows. The symbol snapshot reports `spread_float_flag=1` and 8 reported spread points. This proves only what was observed in these rows; it does not prove the broker spread is fixed.
- The observed raw-record rates are approximately 13.3 records/minute in Run A and 24.6 records/minute in Run B. Median raw inter-record gaps are 2.676 seconds in Run A and 1.379 seconds in Run B; maximum gaps are 33.348 seconds and 16.472 seconds respectively. This is sparse enough to warrant the planned history reconciliation and further session sampling; it is not, by itself, proof of a broker-feed defect or synthetic pricing.
- **Tick-flag versus displayed-price anomaly:** the MQL5 `MqlTick` contract defines `TICK_FLAG_BID=2` and `TICK_FLAG_ASK=4`; therefore a raw `flags=6` row denotes both Bid and Ask changed, while `flags=2` denotes Bid changed only. Run A has 623 rows with flag 6 and 42 with flag 2; Run B has 461 with flag 6 and 10 with flag 2. All 52 flag-2 rows show Bid and Ask unchanged from the previous raw row at the CSV's six-decimal precision. Run B has a further two flag-6 rows where both displayed prices are unchanged from the prior row (the third `flags=6` row in this comparison is the first raw row and has no prior in-capture row). The symbol snapshot reports five digits, point 0.00001 and trade tick size 0.00001; the six-decimal CSV representation should normally expose a tick-size movement. This is an **unresolved integrity anomaly**, not yet proof of a source defect: verify the exact `MqlTick` flags and price formatting using the CopyTicksRange export and source code before accepting the raw feed. MQL5 documents `COPY_TICKS_INFO` as Bid/Ask-change ticks; `TICK_FLAG_BID=2` and `TICK_FLAG_ASK=4`. References: [CopyTicks](https://www.mql5.com/en/docs/series/copyticks) and [MqlTick](https://www.mql5.com/en/docs/constants/structures/mqltick). References: [MQL5 MqlTick flag meanings](https://www.mql5.com/en/docs/constants/structures/mqltick) and [MQL5 tick flag values](https://www.mql5.com/files/book/mql5book.pdf).
- No repeated `tick_time_msc` values appear in either raw capture. Consequently, the captures do not exercise same-millisecond ordering or identical-same-millisecond-record preservation; that deterministic edge case still needs a native test or historical interval that actually contains such a group.
- Run B contains four rows marked `QUALITY_CANDIDATE_EDGE_NOT_MODELLED`. These are observer telemetry labels, **not trades, validated signals, or evidence of a trading edge**.
- The earlier `RUN_INVALID` attempts are properly separate: two were rejected for `SERVER_NOT_PINNED`, one for `SERVER_MISMATCH`, and one for `TESTER_ID_MISSING_OR_INVALID`. Preserve them as guard-test evidence; do not combine them with the valid run files.

## Remaining acceptance work

1. **CopyTicksRange reconciliation — pending and now priority 1.** The exporter compiled cleanly, but no exporter output is present in this evidence folder. Export the exact armed intervals for both run IDs and compare timestamps, same-millisecond ordering, flags, duplicates and missing records against each raw quote file. Specifically investigate the 54 flag/visible-price discrepancies described above. This compares against MT5's available history; it is not an independent exchange feed. No same-millisecond groups occurred in these captures, so that edge case remains untested by this live evidence.
2. **Full MT5 Experts log — pending.** Upload the unedited Experts log covering each runtime start, ARMED transition, heartbeats and normal stop. The event CSVs are useful structured evidence but are not the complete terminal log.
3. **Compiler/build provenance — partial.** The three compile screenshots show 0/0; the runtime records MT5 build 6316. Record the MetaEditor/compiler build and retain full compile transcripts.
4. **Binary provenance — pending.** The compiled EX5 and its SHA-256 are absent. Preserve the exact compiled file and record its hash against build ID `STR1_OBSERVER_0.3.0`; do not substitute another build's EX5.
5. **Market-window coverage — pending.** Run B falls inside the common ICT London Kill Zone (07:00–10:00 GMT / 08:00–11:00 WAT on 13 November 2026), but it lasted only 19m 06.903s after ARMED and the original preset input says `ASIA_QUIET`. A full 45–60-minute sample under an explicitly recorded session convention is still required. For conventional 08:00 GMT London spot-session coverage, start at or after 09:00 WAT; for ICT London Kill Zone coverage, capture within 08:00–11:00 WAT.

Until these are closed and the project-side validator/history reconciliation report no unresolved failures, the overall Stage 1 data-reality gate remains **PENDING** and community distribution remains on hold.

## Safety confirmation

Both valid runs are Exness DEMO on EURUSDm. This is an observer-only build. Keep MT5 Algo Trading OFF and “Allow Algo Trading” unchecked; no live account or manual trade is part of this round.


## Source, binary and privacy findings

- **Source provenance is not complete in the submitted GitHub evidence folder.** The folder contains compiled-test screenshots and runtime CSV outputs, but not the v0.3.0 main EA source, supporting include modules or CopyTicksRange exporter source. The current release directory has source/package landing pages, not the actual source files. A search of the available project Library also found the v0.2 source and the v0.3 implementation brief/preset, but did not locate the v0.3 compiled source tree. The screenshots show that programs compiled in the user's MetaEditor, but do not independently identify the exact source revision or prove which EX5 binary generated these runs.
- **Binary provenance is incomplete.** No compiled `.ex5`, its SHA-256, or source-to-binary manifest is present in the submitted folder. Preserve the exact binary that was attached during these runs and hash that exact file before replacing it with any rebuild.
- **Runtime terminal log is incomplete.** The uploaded `run_events.csv` files are structured lifecycle evidence. The complete MT5 Experts log for each runtime is not in this folder and is still required.
- **Privacy:** `NativeTest/Screenshot (247).png` visibly exposes the demo account login identifier in the MT5 title bar. Do not forward this original screenshot to testers or publish it. Keep the repository private; make a separate redacted copy before any wider sharing. The reviewed CSV symbol snapshots contain no account login, password, investor password, email or other credential field.
- **No manual edits were made to the raw run CSVs or source screenshots.** This report is a separate audit artifact; any corrected session label remains external metadata, not a rewrite of the original CSV.
