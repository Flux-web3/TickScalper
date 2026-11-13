# STR-01 v0.3.0 — Final evidence reconciliation and iteration decision

**Audit date:** 13 November 2026  
**Repository:** `Flux-web3/TickScalper`  
**Evidence round:** Exness Standard MT5 DEMO, EURUSDm, terminal build 6316  
**Observer mode:** read-only  
**Disposition:** v0.3.0 retained as an internal evidence baseline; no v0.3.0 community distribution

## 1. Executive decision

All five original evidence deliverables have been received and reviewed. The additional Run C historical export is also complete and reconciled against the full Task 5 London capture.

The evidence round is now **complete as an investigation**, but STR-01 v0.3.0 is **not accepted as a community-test release**. Two material data-quality issues remain:

1. Run B shows three historical quote records absent from the live raw capture around two terminal connection-loss/reconnect events. The collector treated polls containing only the existing cursor row as CLEAN, with no API error.
2. Across the three fully reconciled capture sequences, 86 records show a documented BID-change flag while both visible Bid and Ask equal the immediately preceding historical record: 42 in Run A, 10 in Run B after restoring the three intermediate ticks, and 34 in Run C. These records are reproduced by CopyTicksRange and are not caused by a mismatch between the live CSV and the later history export.

The right next step is to preserve v0.3.0 unchanged as a baseline and develop **v0.4.0** to address connection-state observability, reconnect recovery, tick-flag quality handling, and same-millisecond cursor edge cases. The community should test v0.4.0 only after the new build passes its internal release gates.

No claim is made that Exness deliberately withheld data or that the 86 flag/value cases prove feed corruption. CopyTicksRange is MT5 terminal history, not an independent exchange feed.

## 2. Evidence receipt and review

| Deliverable | Evidence received | Review result |
|---|---|---|
| Task 1 — historical exports | Run A, Run B and Run C ticks/chunks/summary CSVs | All exports COMPLETE; every chunk OK; row-level comparisons completed |
| Task 2 — MT5 logs | Terminal/Journal, Experts and MetaEditor logs | Reviewed; Run B disconnect/reconnect periods correlated with three extra historical ticks |
| Task 3 — compilation | Compile log and screenshots for EA, exporter and native-test script | 0 errors / 0 warnings for all three programs |
| Task 4 — source and compiled files | Three MQ5/EX5 pairs and complete Include support tree | Files received; read-only source review completed |
| Task 5 — full London capture | Seven CSVs for `20261113T120202_12526840` | 50m 33.581s ARMED; VALID_COMPLETE; no recorded disconnection during this run |

The native test output records `passed=43 failed=0`. Terminal build 6316 is recorded in the runtime evidence. The explicit MetaEditor About/compiler build value remains unverified. EX5 files are present in the owner source evidence folder, but their SHA-256 values and exact binary-to-run provenance still need a formal release manifest. The original R2 ZIP is a separate immutable documentation-only archive and did not contain EX5 files.

## 3. Historical CopyTicksRange reconciliation

### Run A

- Source run: `20261113T050738_68A32D02`
- Live raw rows: 665
- Export rows: 665
- Chunks: 11/11 OK
- Missing timestamps: 0
- Export-only timestamps: 0
- Prices/volume and timestamps: exact row-level match

### Run B

- Source run: `20261113T083231_7C0A52F2`
- Live raw rows: 471
- Export rows: 474
- Chunks: 4/4 OK
- All 471 raw records are present in the historical export.
- Three additional, distinct historical quote records appear at 08:47:19.719, 08:47:20.935 and 08:48:33.442 Lagos time.

The terminal Journal records connection lost at 08:47:09.406, re-authorization at 08:47:11.163 and synchronization at 08:47:14.046. A second loss occurs at 08:48:29.982, followed by re-authorization at 08:48:30.462 and synchronization at 08:48:31.410. Around both windows, the poll log records repeated `copied_count=1`, `new_records=0`, `api_error=0`, `outcome=CLEAN` polls. The additional records occur shortly after these reconnections.

This is strong temporal evidence that the collector did not backfill at least three ticks after reconnect. It does not prove the broker deliberately omitted or withheld those ticks. The cause may involve terminal history synchronization, connection recovery, or the collector's cursor/recovery design.

### Run C — additional verification of Task 5

- Source run: `20261113T120202_12526840`
- Export ID: `RUN_C_20261113`
- Scope: EURUSDm, 1794567723000–1794570756000 (CopyTicksRange request interval)
- Export status: COMPLETE
- Chunks: 11/11 OK
- Live raw rows: 1,311
- Historical export rows: 1,311
- Unique timestamps: 1,311 in each file
- Missing timestamps: 0
- Additional timestamps: 0
- Field mismatches across flags, Bid, Ask, Last, Volume and VolumeReal: 0
- Raw validation: 1,311/1,311 OK
- Poll sync status in raw data: 1,311/1,311 CLEAN

The three Run B history-only records did not recur in Run C. The uninterrupted Run C capture reconciles exactly to the history available in MT5 when the export was performed.

### Scope limit

A CopyTicksRange export checks the selected symbol, mode and time interval against history available in that MT5 terminal at export time. It is a useful collector/history reconciliation, not an independent market-data source and not proof that every upstream market event was delivered.

## 4. Bid-flag / visible-price consistency finding

The MQL5 documentation defines `TICK_FLAG_BID` as indicating that a tick has changed a Bid price and `TICK_FLAG_ASK` as indicating that a tick has changed an Ask price. It also explains that all fields in `MqlTick` are filled on each tick even when some fields have not changed. See [MqlTick structure and flags](https://www.mql5.com/en/docs/constants/structures/mqltick).

After comparing each record with the immediately preceding record in the complete historical sequence:

| Run | Reconciled rows with BID flag but unchanged Bid |
|---|---:|
| Run A | 42 |
| Run B | 10 |
| Run C | 34 |
| **Total observations** | **86** |

For the 34 Run C cases, both Bid and Ask are unchanged relative to the preceding historical record. The records appear in both the live capture and CopyTicksRange with exact equality across the checked fields. They are therefore not explained by CSV serialization or by a missing intermediate Run C tick.

For Runs A and B, the CopyTicksRange exporter flags carry a uniform additional bit 128 compared with the live raw flags (for example, 2 versus 130 and 6 versus 134). The cited MQL5 reference enumerates the documented flag bits but does not define bit 128. No semantic meaning is assigned to that extra bit. Comparisons use documented Bid/Ask bits separately while preserving the original full flag values.

The 86 cases must remain visible in the evidence. Do not edit or delete those raw records, infer a broker fault, or synthesize replacement values. v0.4.0 should add explicit flag/value consistency telemetry and deterministic tests so the behaviour is measurable and can be investigated independently from data collection.

## 5. Task 5 London capture profile

Run `20261113T120202_12526840`:

| Metric | Result |
|---|---:|
| Declared session | LONDON |
| Local time (Lagos, UTC+1) | 12:02:03–12:52:36 |
| GMT | 11:02:03–11:52:36 |
| ARMED duration | 50m 33.581s |
| Raw quotes | 1,311 |
| OnTick callbacks | 1,265 |
| Feature rows | 893 |
| Poll rows | 4,300 |
| Poll API errors | 0 |
| Poll outcomes | 4,300 CLEAN |
| Queue overflows / write failures / field mismatches | 0 / 0 / 0 |
| Final status | VALID_COMPLETE |

The capture had no logged terminal disconnect. It is a qualifying broader London-session sample, not a London-open or ICT kill-zone sample. The difference between raw quote and OnTick callback counts is not, by itself, proof of loss: terminal OnTick delivery may be coalesced, and callbacks are a separate observation stream.

The shorter run `20261113T115536_7B864ADC` lasted 6m 25.138s ARMED and ended with REASON_RECOMPILE. Keep it as supplementary/interrupted evidence; it is not a qualifying long session.

## 6. Source review and engineering implications

The uploaded EA source is observer-only; it contains no order-placement, modification, cancellation or position-management calls.

The following design gaps were found:

- Terminal connection state is written to the startup symbol/environment snapshot, not measured on every poll.
- A positive CopyTicks response that contains only the existing cursor record, has no API error and passes the current prefix reconciliation can be marked CLEAN. That result alone does not distinguish a quiet market from a connection or synchronization problem.
- The live collector does not run an explicit historical gap-backfill procedure after reconnection.
- Raw validation confirms price validity/order and the presence of at least one Bid/Ask flag, but it does not separately compare each flagged side against the prior accepted quote.
- The current live captures do not contain repeated tick_time_msc groups, so the live same-millisecond edge case remains insufficiently exercised.

These are source-level limitations; the run evidence does not prove they caused every flag/value anomaly. The reconnect/backfill gap is specifically supported by Run B's terminal events, poll records and three additional historical ticks.

## 7. Version and community decision

**Decision:** v0.3.0 is frozen as an internal evidence baseline. Do not ask the community to test or redistribute this build. Do not overwrite original sources, binaries, CSVs, logs or immutable v0.3.0 release materials.

The next development target is **STR-01 v0.4.0**, with requirements in [V0.4.0 next-iteration specification](../../../../docs/V0.4.0_NEXT_ITERATION_SPEC_2026-11-13.md). This is a planned engineering iteration, not a built or released binary.

The community test cohort should receive v0.4.0 only after:
- the reconnect/backfill state machine and same-millisecond cursor recovery pass native tests;
- flag/value inconsistencies are preserved and explicitly classified rather than silently ignored or rewritten;
- compilation is clean in a recorded MetaEditor build;
- the expanded native test suite passes in MT5;
- source and compiled binary hashes are recorded and linked to the release identity;
- the read-only safety scan and manual configuration review confirm trading remains impossible;
- internal Exness DEMO smoke tests pass the runtime and reconciliation gates.

## 8. Safety and privacy

- Keep v0.3.0 and v0.4.0 observer-only. No trading or execution functionality is in scope.
- Keep the MT5 Algo Trading toolbar switch OFF and “Allow Algo Trading” unchecked.
- Continue Exness Standard MT5 DEMO and EURUSD only for this iteration. Tickmill remains deferred.
- Keep original evidence unchanged. Do not merge runs, alter timestamps, normalize flags in-place or delete anomalies.
- The private repository contains screenshots/terminal evidence with a demo-account login identifier. Redact before any external distribution; never share credentials.

## 9. Remaining provenance work

- Record the exact MetaEditor About/compiler build.
- Calculate SHA-256 hashes for the three compiled EX5 binaries from the preserved owner build folder.
- Link each runtime capture to the exact source revision and compiled binary used to produce it.
- Keep the original R2 ZIP hash and immutable manifest intact; add a new manifest for any future v0.4.0 build.
