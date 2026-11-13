# STR-01 v0.3.0 — Source and Runtime Snapshot Follow-up

**Review date:** 13 November 2026  
**Evidence reviewed:** the two original Exness DEMO captures, newly uploaded `STR1_Original_Build_2026-11-13` source/binary tree, and screenshots 248–251.  
**Status:** analytical follow-up; does not replace the original CSVs or declare Stage 1 accepted.

## 1. Correct run durations

Durations recomputed from each run's `CAPTURE_ARMED` and `SESSION_STOP` monotonic timestamps:

- **Run A — `20261113T050738_68A32D02`: 50m 06.812s in ARMED.** Meets the requested duration.
- **Run B — `20261113T083231_7C0A52F2`: 19m 06.903s in ARMED.** Supplementary only; below the 45–60-minute target.

The `elapsed_us` summary field includes program lifetime from initial startup, including warm-up. Do not confuse it with time spent ARMED.

## 2. Run-level logger checks

Both captures report `VALID_COMPLETE`, `armed_ever=1`, matching accepted/written counters, zero queue overflows, zero write failures, zero field mismatches and a completed final flush.

| Metric | Run A | Run B |
|---|---:|---:|
| Raw quote rows | 665 | 471 |
| OnTick callback rows | 650 | 358 |
| Feature rows | 783 | 303 |
| Poll rows | 3,659 | 1,546 |
| Event rows | 52 | 21 |
| Raw queue high-water | 7 | 35 |
| Quote-sequence final value | 665 | 471 |
| Queue overflows / write failures / field mismatches | 0 / 0 / 0 | 0 / 0 / 0 |

These are positive logger-completion results. They do not prove that every raw quote's semantics are correct.

## 3. Flag-to-price anomaly and what the source actually checks

Independent row-by-row comparison finds **54 affected raw rows** after excluding each capture's first row (which has no preceding in-capture row):

- Run A: 42 rows with `flags=2` while Bid equals the preceding raw row's Bid.
- Run B: 10 rows with `flags=2` while Bid is unchanged, plus 2 rows with `flags=6` while both Bid and Ask are unchanged.
- This represents 56 field-level flag/value mismatches: 54 Bid-bit mismatches and 2 Ask-bit mismatches.

MQL5 defines `TICK_FLAG_BID` as a Bid-price change and `TICK_FLAG_ASK` as an Ask-price change. `COPY_TICKS_INFO` is documented to return ticks with Bid and/or Ask changes; unchanged fields are filled with their last known values. See [MqlTick flags](https://www.mql5.com/en/docs/constants/structures/mqltick) and [CopyTicks](https://www.mql5.com/en/docs/series/copyticks).

Source review of the newly uploaded original build shows:

1. `Str1RawValidation()` checks positive/finite prices, non-crossed quotes, valid timestamps and non-decreasing timestamp order. It does **not** compare each Bid/Ask flag against an actual price change.
2. `AddQuoteWithContinuity()` checks that at least one of the Bid/Ask flags is present. It does not check that the side identified by a flag actually changed.
3. The exported `bidask_change_valid` callback field is also weaker than its name suggests: the code sets it when at least one Bid/Ask flag is present and the snapshot's time/prices are structurally valid. It does not compare the prices with the preceding tick.

Therefore the 54 anomalous records are currently allowed through the source's structural checks. This is an identified **validation coverage gap**, not yet proof of the underlying cause. It could relate to terminal tick-history semantics, cursor/reconciliation behaviour, or source handling. The exact CopyTicksRange exports are required to narrow it down.

## 4. Callback-to-raw linkage

A timestamp-keyed comparison shows every callback record matches a raw quote record with the same timestamp, and the flags/Bid/Ask values agree exactly:

| Check | Run A | Run B |
|---|---:|---:|
| Raw quote rows | 665 | 471 |
| Callback rows | 650 | 358 |
| Callback rows with same-timestamp raw row | 650 | 358 |
| Raw rows without same-timestamp callback | 15 | 113 |

Of the 54 flagged anomaly rows, 53 also have a same-timestamp callback row repeating the same values. This makes a one-off raw CSV writer formatting issue less likely. It is **not independent confirmation**, because both data streams originate from the same terminal's tick state.

MetaQuotes documents that a new OnTick event is not added to an EA's event queue while another NewTick event is queued or being processed. Therefore callback counts need not equal the number of raw ticks retrieved with CopyTicks; the 15/113 unmatched raw records are not automatically missing records. See [OnTick event handling](https://www.mql5.com/en/docs/event_handlers/ontick).

## 5. Run B startup connectivity and account configuration

Run B's initial symbol snapshot records:

- `TERMINAL.terminal_connected=false`.
- `CLOCKS.time_current_last_known_server=2026.11.13 04:26:36`, while the PC-derived GMT and calculated trade-server time were 07:32:31 at startup.
- `SYMBOL.trade_tick_value`, `trade_tick_value_profit` and `trade_tick_value_loss` recorded as zero.

The Run B poll log then reports 41 warm-up polls with API error `4403` and outcome `HOLD`; it subsequently records a clean warm-up result, a clean prime seed and 1,503 clean ARMED polls. This is consistent with a startup history-synchronisation problem followed by recovery, but the unedited Experts and Journal logs are needed to establish the sequence fully.

A separate difference requires confirmation: Run A's `ACCOUNT.margin_mode=2` (retail hedging), while Run B's `ACCOUNT.margin_mode=0` (retail netting). These values represent different MT5 position-accounting modes, not simply a different spread setting. Both snapshots declare Exness, server `Exness-MT5Trial10`, account mode DEMO and account label Standard Demo. The owner should privately confirm whether both tests used the same demo login. Do not disclose the login number in chat or public evidence. If it was the same login, investigate why the snapshot values differ; if different logins, record that as a test-environment difference.

Reference: [MQL5 account margin-mode values](https://www.mql5.com/en/docs/constants/environment_state/accountinformation).

## 6. Quote activity, spread and feature telemetry

Observed gaps between consecutive raw quote timestamps:

| Metric | Run A | Run B |
|---|---:|---:|
| Minimum gap | 4 ms | 6 ms |
| Median gap | 2.676 s | 1.379 s |
| 90th percentile | 11.095 s | 6.077 s |
| 99th percentile | 23.045 s | 12.026 s |
| Maximum gap | 33.348 s | 16.472 s |

These are gaps between **recorded price-change ticks**, not measured network latency. A long gap may reflect quiet market activity, terminal connectivity or missing history; the CopyTicksRange comparison and platform logs are needed before assigning a cause.

Every accepted raw record in both runs reports an 8.000-tick spread at the recorded precision. This is a property of these samples only; it is not evidence of a fixed or typical Exness spread.

Feature telemetry:
- Run A: 783 rows, zero quality-candidate labels.
- Run B: 303 rows, four `QUALITY_CANDIDATE_EDGE_NOT_MODELLED` labels.
- Those four labels are observer telemetry only; they are not executed trades, a validated edge or a profitability result.

## 7. Evidence status after the new upload

**Task 3 — compilation evidence: submitted.** Screenshots 249–251 show 0 errors and 0 warnings for the EA, exporter and native-test program. Full compile transcripts and the MetaEditor build number remain useful provenance records, but the owner has confirmed Tasks 3 and 4 are treated as uploaded deliverables.

**Task 4 — source and compiled files: submitted.** The repository now contains the three `.mq5` files, their three corresponding `.ex5` files and the full `Include/TickScalper` support tree. The actual files are available for source review. Binary SHA-256 and linkage to the original capture build still need independent verification.

**Still outstanding:**
1. Task 1 — six CopyTicksRange CSV outputs (ticks, chunks and summary for each of Runs A and B), followed by reconciliation.
2. Task 2 — unedited MT5 Experts and Journal logs. The owner intends to collect both together after the current one-hour run.
3. Task 5 — a new 45–60-minute qualifying London-window capture, after Task 1 and source findings are reviewed and the next test is authorised.

## 8. Current decision

**Stage 1 remains PENDING. Community distribution remains on hold.**

Do not start another Stage 1 capture just to obtain more samples before the exact historical tick exports have been reviewed. Keep MT5 Algo Trading OFF and “Allow Algo Trading” unchecked. The EA remains observer-only.

The next immediate deliverable is Task 1's six CSVs. A `COMPLETE` exporter summary means the export process finished; it is not itself a reconciliation PASS.
