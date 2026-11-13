# Final reconciliation and supersession note — 13 November 2026

**This addendum is the final status for this evidence round.** It supersedes the earlier statements below that the Task 5 historical export was pending.

The extra Run C export is now uploaded and reconciled against the complete Task 5 London capture:

- Run C CopyTicksRange summary: `COMPLETE`.
- Chunks: 11/11 `OK`.
- Historical rows: 1,311; live raw rows: 1,311.
- Timestamp-only comparison: 1,311 exact matches, no missing records, no export-only records and no duplicate timestamps.
- Field comparison: zero mismatches across flags, Bid, Ask, Last, Volume and VolumeReal.
- All 1,311 live raw rows passed raw validation and carry CLEAN poll sync status.
- The 34 BID-flag/unchanged-Bid observations are present identically in the live raw file and the range export. Both Bid and Ask equal the preceding historical record for each of those observations.

Final cross-run count is **86 BID-flag/unchanged-Bid observations**: Run A 42, Run B 10 after restoring the three additional history records, and Run C 34. These observations must be preserved and explicitly classified; they are not explained by CSV serialization. The exact semantics/cause remain unresolved, and no broker fault is asserted.

**Final decision:** all five requested deliverables and the extra Run C export are received and reviewed. The v0.3.0 evidence investigation is complete, but Stage 1 data-integrity acceptance remains PENDING. v0.3.0 is frozen as an internal evidence baseline and must not be distributed to community testers. The next engineering target is [STR-01 v0.4.0](../../../../docs/V0.4.0_NEXT_ITERATION_SPEC_2026-11-13.md). The specification addresses per-poll connectivity, fail-closed reconnect/backfill, same-millisecond reconciliation, side-specific flag/value telemetry and source/binary provenance. Community testing is deferred to a v0.4.0-derived release candidate after its internal gates pass.

See [the final reconciliation and iteration decision](FINAL_RECONCILIATION_AND_NEXT_ITERATION_2026-11-13.md).

---

# STR-01 v0.3.0 — Post-upload evidence audit

**Audit date:** 13 November 2026  
**Repository:** `Flux-web3/TickScalper`  
**New evidence folder:** `evidence/project-owner/runtime-smoke-test/STR1_v0.3.0/`  
**Purpose:** reconcile the five evidence deliverables (Tasks 1–5), inspect the logs and source, and update the Stage 1 decision. Original CSVs, logs, source files and EX5 binaries were not modified.

## Executive decision

**All five requested evidence deliverables are now present in GitHub.** Tasks 1 and 2 have been submitted and inspected; Tasks 3 and 4 are present; Task 5 includes a qualifying full-length London-labelled capture.

**Stage 1 is not accepted yet. Community distribution remains on hold.** The historical CopyTicksRange export demonstrates three quote records that were absent from the Run B live observer CSV. The terminal log records connection losses at the corresponding times, while the EA's poll log continued to label the affected polls clean. The new Task 5 run also contains 34 apparent Bid-flag/visible-price discrepancies and needs a corresponding history export before we can certify it.

## Deliverable receipt

| Task | Evidence received | Receipt status |
|---|---|---|
| 1 — CopyTicksRange historical exports | Six CSVs: ticks, chunks and summary for Run A and Run B | **Received and analysed** |
| 2 — MT5 logs | Terminal/Journal log, Experts log and MetaEditor compile log | **Received and analysed** |
| 3 — Compilation results | Three target-program compile records with 0 errors / 0 warnings; screenshots also present | **Received** |
| 4 — Source and compiled files | EA, exporter and native-test MQ5/EX5 plus full Include support tree | **Received and source-reviewed** |
| 5 — New London capture | New 50m 33.581s ARMED capture, with seven CSVs and LONDON input | **Received; duration/session subgate passes** |

Task 3's MetaEditor log confirms clean compile records for:
- `TickScalper_STR1.mq5`
- `STR1_CopyTicksRange_Export.mq5`
- `STR1_NativeTests.mq5`

The target compile records show 0 errors and 0 warnings. The platform log and run snapshots identify MT5 terminal build 6316. An explicit MetaEditor About/build screenshot is not present, so do not equate the terminal build number with a separately verified MetaEditor About value.

The native-test log records `passed=43 failed=0`. The Experts log also records earlier fail-closed setup attempts (missing/invalid Tester ID, server mismatch/not pinned, and missing OS time-sync declaration). Those are failed setup attempts, not failed valid captures; the valid captures later reached ARMED and ended cleanly.

## Task 1 — historical CopyTicksRange export

Both exports completed successfully using `COPY_TICKS_INFO`, the same Exness DEMO profile/server, EURUSDm and terminal build 6316.

| Check | Run A | Run B |
|---|---:|---:|
| Export result | COMPLETE | COMPLETE |
| Chunk count | 11 | 4 |
| Chunk statuses | 11 OK | 4 OK |
| API errors / failed chunks | 0 / 0 | 0 / 0 |
| Export tick rows | 665 | 474 |
| Original raw quote rows | 665 | 471 |
| Export sequence continuous | Yes | Yes |
| Timestamp order monotonic | Yes | Yes |
| Repeated timestamps | 0 | 0 |

Chunk ranges are contiguous with no gaps or overlaps, and chunk row totals match the exporter summaries.

### Exact comparison against the original raw quotes

- **Run A:** all 665 raw rows have an exact timestamp match in the range export. Bid, Ask, Last, volume and volume_real match for every row. The documented Bid/Ask flag bits also match. No export-only or raw-only records were found.
- **Run B:** all 471 original raw rows have an exact timestamp match in the range export, with matching price/volume fields and documented Bid/Ask flag bits. The range export contains **three additional records** that were not written to the live observer's raw CSV:
  - 2026-11-13 08:47:19.719 Lagos time
  - 2026-11-13 08:47:20.935 Lagos time
  - 2026-11-13 08:48:33.442 Lagos time

These are not duplicate timestamps. Each is a distinct quote record with changed visible Bid/Ask values between the adjacent records in the exported history. The Run B live observer therefore omitted three quote records that were available in the later historical range export.

### The logs identify the likely reason for the three omissions

The MT5 terminal/Journal log records actual connection losses during Run B:

| Terminal event (Lagos time) | Historical tick export |
|---|---|
| Connection lost 08:47:09.406; re-authorized 08:47:11.163; terminal synchronized 08:47:14.046 | Two additional ticks at 08:47:19.719 and 08:47:20.935 |
| Connection lost 08:48:29.982; re-authorized 08:48:30.462; terminal synchronized 08:48:31.410 | One additional tick at 08:48:33.442 |

The corresponding Run B poll-log periods show repeated requests with:
- `copied_count=1` (only the already-known cursor record);
- `new_records=0`;
- `api_error=0`;
- `outcome=CLEAN`.

The collector therefore treated the polls as clean even though the terminal was losing and then restoring its broker connection. After reconnect, the three historical ticks did not appear in the live raw CSV; they were recovered by the later CopyTicksRange export.

This is a strong time correlation, not merely a guess. It indicates that transient disconnect/reconnect handling is a likely cause of the Run B omissions. It does **not** establish malicious or deliberate data withholding by Exness.

MetaQuotes documents that CopyTicks initiates synchronization of the terminal's local tick database and can download missing tick history from the trade server; if synchronization is incomplete, available ticks may be returned while synchronization continues. See [MetaQuotes CopyTicks documentation](https://www.mql5.com/en/docs/series/copyticks). The later historical export is therefore not guaranteed to be identical to what the live collector saw at the original moment.

### Corrected flag/price finding

The earlier pre-export comparison counted 54 rows. The full range export adds the three missing Run B ticks to the event sequence; two of the earlier Run B comparisons were caused by those missing intermediate records.

With the complete exported sequence:
- Run A: **42** rows remain with the documented Bid-change bit set while Bid is unchanged from the preceding exported tick.
- Run B: **10** rows remain with the Bid-change bit set while Bid is unchanged from the preceding exported tick.
- **Total: 52 affected rows** across the two historical captures.

The exported flags are consistently 128 higher than the original raw flags (for example, raw 2 becomes export 130; raw 6 becomes export 134). Official MQL5 documentation lists the defined MqlTick flags as 2, 4, 8, 16, 32 and 64; it does not define bit 128. The comparison therefore preserves the full exported flags and compares only the documented Bid/Ask bits. No meaning is assigned to the extra bit pending authoritative explanation. See [MqlTick flags](https://www.mql5.com/en/docs/constants/structures/mqltick).

The 52 flag/visible-price cases remain unresolved: CopyTicksRange reproduces the same timestamps, prices and documented quote bits, so they are not explained by the raw CSV writer alone. They could reflect terminal/broker tick semantics or source/cursor behaviour. They must not be silently removed or relabelled.

## Task 2 — MT5 logs

The uploaded logs cover the day's MT5 activity and the valid runs:

- `20261113.log`: terminal/Journal-level activity, startup, server connection state, Expert/script load/removal, and network connection events.
- `20261113 (2).log`: Experts output, including native-test results, EA initialization, state changes, exporter completion messages and finalization.
- `metaeditor.log`: compilation history for the three relevant MQL5 programs.

The same demo login was used throughout the terminal's recorded authorizations (the login number is intentionally not reproduced here). Run B's startup snapshot recorded `TERMINAL_CONNECTED=false` and a zero margin-mode value while the terminal was not connected. The platform log then shows successful Exness DEMO authorization and explicitly reports hedging mode before Run B reached ARMED. Later connected snapshots (Run A and Task 5) also report hedging mode. The Run B zero value is therefore not evidence of a different account; it was captured during the disconnected startup condition and should be treated as unreliable.

There are also two terminal disconnections at 09:16:49 and 09:23:05 Lagos time, between Run B and the later Task 5 run. No disconnect is recorded during the new Task 5 capture from 12:02 to 12:52 Lagos time.

## Task 5 — qualifying London-labelled capture

The new run is `20261113T120202_12526840`.

| Check | Result |
|---|---|
| Input session label | `LONDON` |
| Local time | 12:02:03–12:52:36 Lagos (UTC+1) |
| GMT time | 11:02:03–11:52:36 |
| Time in ARMED | **50m 33.581s** |
| Raw quote rows | 1,311 |
| OnTick callback rows | 1,265 |
| Feature rows | 893 |
| Poll rows | 4,300 |
| Poll API errors | 0 |
| Poll outcomes | 4,300 CLEAN |
| ARMED polls with new records | 1,311 |
| Queue overflows / write failures / field mismatches | 0 / 0 / 0 |
| Final status | `VALID_COMPLETE` |

The capture starts well after the conventional London spot-session open and falls within the broader London trading session. It is not a London-open sample or the earlier ICT London Kill Zone. It does meet the requested 45–60-minute duration with the input explicitly set to `LONDON`.

The terminal log shows the historical exporters ran while this EA capture was active; both completed before the EA was stopped. The EA subsequently ended normally with all 1,311 raw rows and all auxiliary stream counters flushed and matched.

The run contains **34 raw rows** with the Bid-change bit set while the visible Bid equals the preceding raw row. All 1,265 callback records match a raw quote at the same timestamp with the same flags/Bid/Ask. The full raw sequence is time-monotonic, has no repeated timestamps, and every raw row is structurally marked `OK`. All accepted rows show an 8-tick spread in this sample; this is a sample observation, not proof of a fixed broker spread.

A shorter London-labelled run `20261113T115536_7B864ADC` lasted only 6m 25.138s and ended because of `REASON_RECOMPILE`. It is supplementary evidence, not the qualifying Task 5 run.

## Source-level finding and required engineering action

Source review confirms the EA is observer-only; it does not contain order-placement or position-management calls.

However, the collector's current connection handling is insufficient for data-reality certification:
- `TERMINAL_CONNECTED` is recorded in the startup snapshot but is not checked on each collection poll.
- A `CopyTicks()` response containing only the current cursor record (`copied_count=1`, `new_records=0`) and no API error is treated as CLEAN.
- The source does not perform an explicit historical backfill of the gap after a connection loss/reconnect.
- The source's quote validation checks price validity, ordering and the presence of at least one Bid/Ask flag; it does not compare each Bid/Ask flag bit with a numerical change of that side.

Recommended next source revision:
1. Record terminal connection state in poll telemetry and treat confirmed disconnection as HOLD/UNSYNCED, not a normal clean market poll.
2. On reconnect, explicitly backfill the interval from the last accepted cursor through the current terminal time with CopyTicksRange, and reconcile the active-millisecond prefix before appending rows.
3. Do not declare recovery complete until the backfill has been fetched cleanly and all intervening ticks have been accounted for.
4. Add tests for disconnect/reconnect with missing intermediate ticks, unchanged Bid/Ask with flags, repeated millisecond groups and history-sync timeouts.
5. Preserve original raw files; do not patch the old evidence in place.

## Further verification required for Task 5

The 50-minute Task 5 raw file has 34 flag/visible-price cases. Its matching historical range export has not been produced yet. To ensure the same issue is not hiding missing intermediate ticks, one additional export is recommended for the new capture:

- Source run ID: `20261113T120202_12526840`
- Tester ID: `TESTER-001`
- Symbol: `EURUSDm`
- From (GMT): `2026-11-13 11:02:03`
- To (GMT): `2026-11-13 11:52:36`
- `InpFromMsc=1794567723000`
- `InpToMsc=1794570756000`
- Output ID: `RUN_C_20261113`

This is an additional verification export for Task 5, not one of the original six Task 1 files. It should create the usual ticks, chunks and summary CSVs.

## Remaining release provenance

The three source files, three EX5 binaries and complete Include tree have been uploaded. Source review is complete. The GitHub file/blob identities establish which files were uploaded, but the binary SHA-256 values have not been independently calculated here. The terminal build is 6316; the explicit MetaEditor About/build value is not present in the uploaded evidence.

## Final gate decision

**Tasks 1–5 evidence submitted. Stage 1 acceptance remains PENDING. Community distribution remains on hold.**

The primary blocker is the collector's failure to detect/backfill ticks through a confirmed network disconnect, demonstrated by three Run B records recovered by the later range export. The 52 historical flag/price cases and 34 Task 5 cases also require investigation. The additional Run C range export and a corrected source revision with disconnect/recovery tests are the next closure steps.

Keep MT5 Algo Trading OFF and “Allow Algo Trading” unchecked. STR-01 remains a read-only Exness DEMO observer.
