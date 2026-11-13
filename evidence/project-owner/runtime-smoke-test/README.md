# Controlled Exness DEMO runtime smoke test

## Current evidence status — 13 November 2026

Two valid Exness DEMO runtime capture sets have been uploaded under `TickScalper/STR1_v0.3.0/`.

- **Run A — `20261113T050738_68A32D02`:** reached `ARMED`, captured for **50m 06.812s**, stopped normally with `VALID_COMPLETE`, and includes all seven expected CSVs. The duration and basic logger/counter checks pass.
- **Run B — `20261113T083231_7C0A52F2`:** reached `ARMED`, captured for **19m 06.903s**, and stopped with `VALID_COMPLETE`. It is a supplementary run; it does not meet the 45–60-minute duration target.
- The owner identifies Run B as the **intended London-session test**, not an Asian-session test. Its preset metadata still says `ASIA_QUIET`; do not rewrite the original CSV. The logged interval is 07:32–07:52 GMT on 13 November 2026, before the conventional 08:00 GMT London open, so it is best described as a European pre-London sample for market-window analysis.
- Three compilation screenshots and one native-test screenshot are present. The reported results are 0 errors/0 warnings for all three programs and 43 native tests passed / 0 failed. Full compiler transcripts and the full MT5 Experts log are not present.
- A raw-quote flag/price consistency anomaly remains unresolved: **55 rows** across the two valid captures have flag values that do not reconcile with visible Bid/Ask changes at the exported precision. Independent `CopyTicksRange()` reconciliation is required before logger integrity can be certified.
- The second run also contains 41 startup warm-up polls with `ERR_HISTORY_TIMEOUT (4403)`; the EA held during warm-up, recovered, reached `ARMED`, and then recorded cleanly.

## Gate decision

**Stage 1 remains PENDING. Community distribution is on hold.**

Do not treat `VALID_COMPLETE` as a complete Stage 1 acceptance result: it confirms the logger's run-level completion status, not the outstanding independent data-integrity checks.

## Required closure items

1. Export the exact ARMED intervals for both valid run IDs with the CopyTicksRange exporter.
2. Reconcile timestamps, ordering, flags, duplicates and missing records against each raw quote CSV; specifically resolve the 55 flag/visible-price discrepancies.
3. Upload the unedited MT5 Experts log covering startup, warm-up, ARMED transition, heartbeats and stop.
4. Preserve the exact compiled EX5 and record its SHA-256 against build ID `STR1_OBSERVER_0.3.0`.
5. Record the MetaEditor/compiler build and retain full compile transcripts.
6. Run a new **45–60-minute post-open London sample**, beginning at or after 09:00 Lagos time (08:00 GMT), with the session input set to `LONDON`.
7. Keep MT5 Algo Trading OFF and “Allow Algo Trading” unchecked. This remains an observer-only DEMO test.

See `AUDIT_REVIEW_2026-11-13.md` and `INDEPENDENT_RECHECK_2026-11-13.md` for the detailed evidence review.
