# STR-01 v0.3.0 — Runtime evidence status

**Evidence status — 13 November 2026:** all five original deliverables and the additional Run C historical export are present and reconciled. v0.3.0 is archived as an internal evidence baseline and is **not approved for community testing**.

## Deliverables received

| Task | Evidence | Review result |
|---|---|---|
| 1 — Historical tick exports | Run A, Run B and Run C: ticks/chunks/summary CSVs | COMPLETE exports; all chunks OK; row-level comparisons completed |
| 2 — MT5 logs | Terminal/Journal log, Experts log and MetaEditor log | Reviewed; Run B connection losses correlate with three missing live-capture records |
| 3 — Compilation | MetaEditor compile log and screenshots | EA, exporter and native tests show 0 errors / 0 warnings |
| 4 — Source and binaries | Three MQ5 sources, three EX5 binaries and complete Include tree | Received and source-reviewed; EX5 SHA-256 and exact run provenance remain open |
| 5 — New London capture | Run `20261113T120202_12526840` and seven CSVs | LONDON; 50m 33.581s ARMED; VALID_COMPLETE |

Native tests reported 43 passed / 0 failed. The terminal build is 6316. The exact MetaEditor About/compiler build value has not yet been independently recorded.

## Final reconciliation findings

### Run A

665 raw rows and 665 historical rows. All timestamps and checked fields match exactly. No missing or additional records.

### Run B

471 raw rows and 474 historical rows. All live raw rows are present, plus three additional historical records at 08:47:19.719, 08:47:20.935 and 08:48:33.442 Lagos time. The terminal Journal records two disconnect/reconnect events shortly before these records. Polls around the periods repeatedly report only the existing cursor row, zero new records, no API error and CLEAN.

This strongly suggests that v0.3.0 did not backfill historical ticks after reconnect. It does not prove deliberate broker withholding.

### Run C — Task 5 verification

The 1,311-row historical export reconciles exactly with the 1,311-row Task 5 raw capture:
- 11/11 chunks OK; summary COMPLETE.
- 0 missing timestamps; 0 export-only timestamps.
- 0 mismatches across flags, Bid, Ask, Last, Volume and VolumeReal.
- 1,311/1,311 raw rows validation OK.
- No repeated timestamps in this capture.

The Run B history-only tick discrepancy did not recur in this uninterrupted Run C session.

### Flag/value consistency

Across full historical sequences, there are 86 records where the documented BID-change flag is present although Bid is unchanged from the immediately preceding record: 42 in Run A, 10 in Run B after inserting the three additional ticks, and 34 in Run C. The 34 Run C records are present identically in live raw and history exports; they are not a CSV mismatch. The Ask value is also unchanged in these 34 Run C cases.

The exporter adds a uniform bit 128 to historical flags in Runs A and B, while Run C's exported flags exactly match its live capture. MQL5 documentation does not define bit 128. The full original integer flags are preserved; no meaning is assigned to that bit. All documented Bid/Ask bits are compared independently.

These observations need explicit quality telemetry in v0.4.0. Do not rewrite, drop or normalize the historical tick records, and do not infer a broker feed fault without independent corroboration.

## Source-level engineering findings

- The EA is read-only and source review found no trade-placement/position-management calls.
- `TERMINAL_CONNECTED` is recorded at startup, not checked in each poll.
- A poll containing only the current cursor record, with no API error and a matching prefix, can be marked CLEAN.
- There is no explicit post-reconnect historical backfill in the current live collector.
- Raw validation checks valid prices/order and the presence of at least one Bid/Ask flag, but does not independently compare each flagged side with its prior price.
- Same-millisecond duplicate/prefix behaviour is not fully exercised by the live captures.

## Iteration decision

**v0.3.0 is preserved as an internal baseline; no community distribution.** The next target is [STR-01 v0.4.0](../../../../docs/V0.4.0_NEXT_ITERATION_SPEC_2026-11-13.md), which must implement and test connection-state tracking, bounded reconnect backfill, same-millisecond prefix reconciliation and explicit flag/value quality telemetry.

Community testing should use a v0.4.0 release candidate only after compile, native-test, provenance, read-only safety and internal Exness DEMO runtime/reconciliation gates all pass and the project owner approves distribution.

## Evidence links

- [Final reconciliation and iteration decision](STR1_v0.3.0/FINAL_RECONCILIATION_AND_NEXT_ITERATION_2026-11-13.md)
- [Task 1 Run A, B and C exports](STR1_v0.3.0/export/)
- [v0.3.0 runtime CSVs and logs](STR1_v0.3.0/)
- [Original source and compiled files](STR1_Original_Build_2026-11-13/)
- [v0.4.0 next-iteration specification](../../../../docs/V0.4.0_NEXT_ITERATION_SPEC_2026-11-13.md)

## Safety and privacy

Keep MT5 Algo Trading OFF and “Allow Algo Trading” unchecked. Use Exness DEMO only and do not place manual trades. Keep this repository private. Redact demo-account login identifiers from screenshots before external sharing, and never upload passwords or credentials.
