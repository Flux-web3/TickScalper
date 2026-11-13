# STR-01 v0.3.0 — Runtime evidence status

**Evidence status — 13 November 2026:** all five requested deliverables are now present in this repository. The full audit and supporting files are linked below.

## Deliverables received

| Task | Evidence | Review result |
|---|---|---|
| 1 — Historical tick exports | Six CopyTicksRange CSVs for Runs A and B | Both exports COMPLETE; Run B history contains 3 additional ticks absent from its live raw CSV |
| 2 — MT5 logs | Terminal/Journal log, Experts log and MetaEditor log | Received; logs show two connection losses during Run B around the three recovered ticks |
| 3 — Compilation | MetaEditor compile log and screenshots | The EA, exporter and native tests show 0 errors / 0 warnings; 43 native tests passed / 0 failed |
| 4 — Source and binaries | Three MQ5 sources, three EX5 binaries and complete Include tree | Received and source-reviewed; EX5 SHA-256 values not yet independently recorded |
| 5 — New London capture | Run `20261113T120202_12526840` and seven CSVs | `LONDON`, 50m 33.581s in ARMED, `VALID_COMPLETE` |

## Critical findings

1. **Run A history comparison:** 665 original raw rows and 665 CopyTicksRange rows. All rows match by timestamp and price/volume fields; no extra or missing records were found.
2. **Run B history comparison:** 471 original raw rows versus 474 CopyTicksRange rows. All original rows are present in the export, plus three extra quote records at 08:47:19.719, 08:47:20.935 and 08:48:33.442 Lagos time.
3. **Connection-loss correlation:** the MT5 Journal records server connection losses at 08:47:09.406 and 08:48:29.982, followed by re-authorization and synchronization. Around those intervals, the EA poll log repeatedly records only the prior cursor tick (`copied_count=1`, `new_records=0`, `api_error=0`, `CLEAN`). The three ticks appear in the later history export but not the live raw file. This strongly suggests the observer failed to backfill ticks after transient disconnects.
4. **Flag/price consistency:** after inserting the three recovered Run B ticks, 52 historical rows remain where the documented Bid-change flag is set but Bid does not differ from the preceding exported record (42 Run A, 10 Run B). The new Task 5 raw capture has 34 more such cases; its range export is not yet available.
5. **Task 5 result:** the new run started at 12:02:03 Lagos / 11:02:03 GMT, ended at 12:52:36 Lagos / 11:52:36 GMT, and remained ARMED for 50m 33.581s. Its `InpSessionLabel` is `LONDON`. It is a valid broader London-session sample, not a London-open sample.
6. **Run B startup snapshot:** the terminal was disconnected when the startup snapshot was written. The platform log later records Exness DEMO authorization and hedging mode. The zero margin-mode value in that disconnected snapshot should not be treated as evidence of a second account.

The exporter files all report `COMPLETE`; every chunk is `OK`, with no chunk API errors. COMPLETE means the export process completed, not that data reconciliation passed.

## Next closure actions

- Review and correct the collector's reconnect handling. The current source records `TERMINAL_CONNECTED` only in the startup snapshot; it does not record connection state on each poll or perform explicit gap backfill after reconnect.
- Investigate the 52 historical flag/price cases; do not silently remove or rewrite them.
- Export the new Task 5 interval as a third historical range check:
  - Source run ID: `20261113T120202_12526840`
  - Symbol: `EURUSDm`
  - `InpFromMsc=1794567723000`
  - `InpToMsc=1794570756000`
  - Output ID: `RUN_C_20261113`
- Compare the third export with the 1,311 Task 5 raw quote rows, particularly its 34 apparent flag/price cases.
- Record EX5 SHA-256 hashes and the explicit MetaEditor About/build value as release provenance.

## Gate decision

**All five evidence tasks are submitted. Stage 1 acceptance remains PENDING. Community distribution is on hold.**

Keep MT5 Algo Trading OFF and “Allow Algo Trading” unchecked. STR-01 remains a read-only Exness DEMO observer.

## Evidence links

- [Post-upload evidence audit](https://github.com/Flux-web3/TickScalper/blob/main/evidence/project-owner/runtime-smoke-test/STR1_v0.3.0/POST_UPLOAD_EVIDENCE_AUDIT_2026-11-13.md)
- [Task 1 exports](https://github.com/Flux-web3/TickScalper/tree/main/evidence/project-owner/runtime-smoke-test/STR1_v0.3.0/export)
- [Source and compiled files](https://github.com/Flux-web3/TickScalper/tree/main/evidence/project-owner/runtime-smoke-test/STR1_Original_Build_2026-11-13)
- [Runtime CSVs and logs](https://github.com/Flux-web3/TickScalper/tree/main/evidence/project-owner/runtime-smoke-test/STR1_v0.3.0)

## Privacy

Keep this private repository restricted. The original native-test screenshot and some terminal screenshots expose the demo-account login identifier. Redact those images before any external sharing. Never upload passwords or credentials.
