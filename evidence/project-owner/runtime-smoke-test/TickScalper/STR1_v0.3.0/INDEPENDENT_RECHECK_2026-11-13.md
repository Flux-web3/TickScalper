# STR-01 v0.3.0 — Independent CSV Recheck

**Date:** 13 November 2026  
**Repository:** `Flux-web3/TickScalper`  
**Evidence directory:** `evidence/project-owner/runtime-smoke-test/TickScalper/STR1_v0.3.0/`  
**Purpose:** Independently recheck the uploaded CSV evidence and reconcile it with the existing `AUDIT_REVIEW_2026-11-13.md`. Original evidence files were not modified.

## Recheck result

The independent checks agree with the principal numerical findings in the existing audit review:

| Check | Run A — `050738_68A32D02` | Run B — `083231_7C0A52F2` |
|---|---:|---:|
| Raw quote rows | 665 | 471 |
| Raw validation = OK | 665 | 471 |
| Feature eligible = 1 | 665 | 471 |
| Poll sync status = CLEAN | 665 | 471 |
| Quote sequence gaps | 0 | 0 |
| Backwards tick timestamps | 0 | 0 |
| Repeated tick timestamps | 0 | 0 |
| Spread arithmetic discrepancies | 0 | 0 |
| Flag 2 rows | 42 | 10 |
| Flag 2 rows with Bid and Ask unchanged from preceding raw row | 42 | 10 |
| Flag 6 rows with Bid and Ask unchanged from preceding raw row | 0 | 2 |

The unresolved flag/price discrepancy therefore totals **54 rows** (42 + 10 + 2). The first raw row of each capture is excluded because it has no preceding in-capture row. This was independently recomputed from both raw quote CSVs using the exported six-decimal Bid/Ask fields and adjacent raw-row comparisons. It is not appropriate to certify raw tick fidelity until the exact source and a CopyTicksRange export for the same intervals are compared.

The raw quote streams themselves are sequential and time-monotonic in both captures. Each row has `raw_validation=OK`, `feature_eligible=1` and `poll_sync_status=CLEAN`. The exported spread arithmetic is internally consistent. These are positive structural checks, but they do not resolve the flag discrepancy.

### Additional bitwise flag-to-price cross-check

A second field-level pass compared each row's `TICK_FLAG_BID` bit (2) with whether Bid changed from the preceding raw row, and its `TICK_FLAG_ASK` bit (4) with whether Ask changed. This confirms the row-level discrepancy count rather than finding additional affected rows:

- Run A: 42 distinct rows have `flags=2` while Bid is unchanged; Ask remains unchanged as expected. No other field-level mismatch was found.
- Run B: 10 distinct rows have `flags=2` while Bid is unchanged, plus 2 distinct `flags=6` rows where both Bid and Ask are unchanged. Those two rows produce four field-level bit/value mismatches (two Bid and two Ask), but count as two affected rows.
- Combined: **54 affected rows and 56 field-level bit/value mismatches** (54 Bid-flag mismatches and 2 Ask-flag mismatches).
- The first raw record in each capture was separately checked against its logged pre-arm state sample; Bid and Ask both changed and its `flags=6` value is consistent. It is not included in the 54-row discrepancy count.

This remains an unresolved logger/history consistency finding. It does not establish whether the defect is in the source capture logic, tick formatting, cursor/reconciliation logic, or the available terminal history. The exact CopyTicksRange export and source revision are still required.

## OnTick-to-raw cross-stream linkage

A separate timestamp-keyed comparison matched every uploaded `ontick_callbacks.csv` record to a raw quote row with the same `snap_time_msc` / `tick_time_msc`. For all matched records, the callback's `snap_flags`, `snap_bid` and `snap_ask` exactly equal the raw quote's `flags`, `bid` and `ask`:

| Check | Run A | Run B |
|---|---:|---:|
| Raw quote rows | 665 | 471 |
| OnTick callbacks | 650 | 358 |
| Callbacks with exact raw timestamp match | 650 | 358 |
| Matched callback rows with identical flags/Bid/Ask | 650 | 358 |
| Raw rows with no same-timestamp OnTick callback | 15 | 113 |

All 54 raw flag/price discrepancy rows were also checked against callback output. **53 of 54** have an exact-time OnTick counterpart that repeats the same flags and visible Bid/Ask values: 41 of the 42 Run A rows and all 12 Run B rows. The remaining Run A discrepancy is raw quote sequence 283, which has no exact-time callback row. Each of the 53 matching anomaly callbacks carries `bidask_change_valid=1`; without the source definition of that field, this value must not be interpreted as proof that the flagged side's price numerically changed. It did not reject these rows.

Interpretation:
- The same timestamped flag/price values appear in both output streams, so the finding is not isolated to the `raw_quotes.csv` file. This cross-stream agreement is not an independent market-feed check: both streams come from the same MT5 terminal and may expose the same underlying tick state.
- The 15 and 113 raw rows without a same-timestamp callback are not automatically missing data. MetaQuotes documents that `OnTick()` is not a one-to-one handler for every incoming tick; several changes may be coalesced into one notification. The raw CopyTicks stream and callback stream must remain separate, as the specification requires.
- The callback match does not resolve the flag/value anomaly. Exact-interval CopyTicksRange output and the exact MQL5 source are still needed to distinguish terminal-history semantics, source cursor handling and any shared serialization/validation behaviour.

Reference: [MetaQuotes CopyTicks documentation — OnTick event coalescing](https://www.mql5.com/en/docs/series/copyticks).

## Runtime durations and completion

Durations recomputed from the `CAPTURE_ARMED` and `SESSION_STOP` monotonic timestamps in the run-event CSVs:

- **Run A:** 3,006.811857 seconds = **50m 06.812s**. Meets the 45–60-minute target.
- **Run B:** 1,146.902562 seconds = **19m 06.903s**. Does not meet the duration target.

Both summaries show `VALID_COMPLETE`, matching accepted/written counters, zero queue overflows, zero write failures, zero field mismatches and completed final flush. These are logger completion checks, not a substitute for full Stage 1 acceptance.

## Run B — owner-declared session and clock reconciliation

The owner explicitly identifies Run B as the intended **London-session** test, not an Asian-session test. Preserve that declaration in review metadata; do not silently relabel the user's intent.

The original run data, however, records:
- PC local start: 08:32:31 Lagos time (UTC+1)
- ARMED: 08:33:14 Lagos time
- PC local stop: 08:52:21 Lagos time
- Derived GMT interval: 07:32:31–07:52:21
- Original preset session input: `ASIA_QUIET`

On 13 November 2026, the UK was on GMT (UTC+0). Under the conventional 08:00 UK/GMT London spot-FX session open, this interval is pre-open. However, the owner's London classification is also consistent with the commonly used ICT London Kill Zone definition of 02:00–05:00 New York time. U.S. daylight saving had ended on 1 November 2026, so that window mapped to 07:00–10:00 GMT / 08:00–11:00 Lagos WAT on the test date. Run B's 07:32:31–07:52:21 GMT interval (08:32:31–08:52:21 WAT) falls inside that ICT window. Therefore classify it as **owner-declared LONDON / ICT London Kill Zone partial capture**, while noting that it was pre-open under the conventional 08:00 GMT spot-session definition and overlaps the late Tokyo trading window. Preserve the original snapshot value `ASIA_QUIET`; do not edit the CSV. Correct the next preset/input to `LONDON` and record the session convention separately. Run B is only 19m 06.903s after ARMED, so it still fails the 45–60-minute duration target under either convention. For the next qualifying capture, remain inside the chosen window for at least 45–60 minutes after ARMED: for conventional London spot hours, start at or after 09:00 WAT; for the ICT London Kill Zone on this date, use 08:00–11:00 WAT. Sources: [ICT Kill Zone times](https://www.ictkillzone.com/ict-kill-zones), [U.S. Naval Observatory 2026 DST dates](https://aa.usno.navy.mil/calculated/daylightsaving?submit=Get+Data&year=2026), [UK clock changes](https://www.gov.uk/when-do-the-clocks-change).

## Run B startup history synchronisation

The Run B poll log contains **41** warm-up polls with API error `4403` and outcome `HOLD`. It then records one clean warm-up result, one clean prime-seed result and **1,503** clean ARMED polls. The event log shows ARMED at 08:33:14 Lagos time, followed by a normal capture period and a `VALID_COMPLETE` stop.

Interpretation: a transient startup/history-synchronisation delay was recorded and the hold-until-clean path recovered. It is not evidence of a post-ARMED collector failure. The full Experts log is still needed to corroborate the terminal-side sequence.

## Feature telemetry

- Run A: 783 feature rows; zero quality-candidate rows.
- Run B: 303 feature rows; four rows labelled `QUALITY_CANDIDATE_EDGE_NOT_MODELLED`.
- Those four rows are observer telemetry labels only. They are not executed trades, validated signals, or proof of a profitable edge.

## Evidence inventory and limitations

The folder inventory contains:
- Three compilation screenshots.
- One native-test screenshot.
- Two seven-file valid runtime capture sets.
- Four one-row invalid-attempt event files.
- The existing detailed audit review.

The previously reported screenshot results are 0 errors / 0 warnings for the EA, CopyTicksRange exporter and native test program, plus 43 native tests passed / 0 failed. Full compiler transcripts and the full MT5 Experts log are not in the evidence folder.

The runtime evidence directory does **not** contain a CopyTicksRange export for either valid run, nor the MQL5 source files or compiled EX5. The repository's current main-branch file tree also does not contain the EA/exporter source. Therefore this recheck cannot independently inspect the implementation, reproduce the compile, verify the EX5 hash, or determine the exact cause of the flag anomaly. The full compiler transcripts, MetaEditor build number and unedited MT5 Experts logs are also not included.

## Exact CopyTicksRange windows

Use `COPY_TICKS_INFO` with symbol `EURUSDm` and preserve all returned rows oldest-to-newest.

| Run | From (GMT) | To (GMT) | `from_msc` | `to_msc` |
|---|---|---|---:|---:|
| A | 2026-11-13 04:07:38 | 2026-11-13 04:57:44 | 1794542858000 | 1794545864000 |
| B | 2026-11-13 07:33:14 | 2026-11-13 07:52:21 | 1794555194000 | 1794556341000 |

These boundaries use the CAPTURE_ARMED and SESSION_STOP server/GMT event times. Compare `tick_time_msc`, flags, Bid/Ask, same-millisecond ordinals, exact counts and duplicates. Any incomplete range or unresolved error is INCOMPLETE, not PASS. This is reconciliation against MT5's available terminal history, not an independent exchange feed.

## Quote-age telemetry recheck

Run A contains 783 feature rows; the first state-change and first feature-sample rows explicitly use `NA / UNAVAILABLE_NEVER_OBSERVED`, and the remaining 781 rows have status OK with non-zero ages. Run B contains 303 rows; the first three rows explicitly use the unavailable status, and the remaining 300 have status OK with non-zero ages. This supports the correction to the old zero-age state-change defect; it is not a network-latency measurement.

## Privacy and source provenance

The NativeTest screenshot displays the demo-account login identifier in the MT5 title bar. Keep the original screenshot in this private repository only; make a redacted copy before sharing it outside the project. The reviewed CSV symbol snapshots do not include account login, passwords, investor passwords, email or phone fields.

The actual v0.3 source tree, exporter source, EX5 binary and EX5 SHA-256 are not present in the submitted folder/repository snapshot. The screenshots evidence the compile and native-test outcomes but do not identify the exact source revision or binary used to generate the data.

## Decision and next gate

**Stage 1 remains PENDING. Do not begin community distribution.**

Priority order:
1. Supply both CopyTicksRange exports and reconcile the 54 flag/visible-price discrepancies.
2. Supply the complete Experts log for both valid runs.
3. Supply the exact EA/exporter/native-test source revision used and the compiled EX5 with SHA-256/build provenance.
4. Correct the next preset's session input to `LONDON`, explicitly record the chosen convention (ICT London Kill Zone or conventional London spot-session hours), and run a full 45–60-minute sample after ARMED within that window.
5. Re-run the complete project-side validator and update the acceptance record only after all unresolved checks are closed.

Keep the EA observer-only. MT5 Algo Trading must remain OFF and “Allow Algo Trading” unchecked.
