# Controlled Exness DEMO runtime smoke test

## Current evidence status — 13 November 2026

Two valid Exness DEMO runtime capture sets have been uploaded under `TickScalper/STR1_v0.3.0/`.

- **Run A — `20261113T050738_68A32D02`:** reached `ARMED`, captured for **50m 06.812s**, stopped normally with `VALID_COMPLETE`, and includes all seven expected CSVs. Runtime duration, schema, raw sequence, poll-to-raw mapping, counters, queue and final-flush checks pass on the uploaded data.
- **Run B — `20261113T083231_7C0A52F2`:** reached `ARMED`, captured for **19m 06.903s**, and stopped with `VALID_COMPLETE`. It is supplementary and does not meet the 45–60-minute duration target.
- The owner identifies Run B as the **intended London-window test**, not an Asian-session test. Its preset metadata still says `ASIA_QUIET`; do not rewrite the original CSV. Keep `owner_declared_session=LONDON` separately from `captured_input_session=ASIA_QUIET`. The logged interval is 07:32–07:52 GMT on 13 November. It falls inside the commonly used ICT London Kill Zone (02:00–05:00 New York time, which mapped to 07:00–10:00 GMT / 08:00–11:00 WAT after U.S. DST ended on 1 November), but before the conventional 08:00 GMT London spot-FX open (09:00 WAT). It also overlaps the late Tokyo window. The owner's LONDON classification is consistent if the intended convention was ICT; record the convention explicitly rather than treating the session label as self-evident. Run B remains too short at 19m 06.903s after ARMED.
- Three compilation screenshots and one native-test screenshot are present. They show 0 errors/0 warnings for all three programs and 43 native tests passed / 0 failed. Full compiler transcripts, MetaEditor build number and the full MT5 Experts logs are not present.
- The deeper raw-quote audit found **54 flag/visible-price discrepancies** across the two captures: 42 in Run A and 12 in Run B after excluding the first row of each capture, which has no preceding in-capture row. Exact `CopyTicksRange()` reconciliation and source/serialization verification are required before logger integrity can be certified.
- Run B contains 41 startup warm-up polls with `ERR_HISTORY_TIMEOUT (4403)`; the EA held during warm-up, recovered, reached `ARMED`, and then recorded 1,503 clean ARMED polls.

## Gate decision

**Run A passes the runtime-duration subgate. Stage 1 remains PENDING because full raw-data integrity and provenance are not yet closed. Community distribution is on hold.**

Do not treat `VALID_COMPLETE` as a complete Stage 1 acceptance result: it confirms the logger's run-level completion status, not the outstanding independent data-integrity checks.

## Required closure items

1. Export both exact ARMED intervals using the CopyTicksRange exporter and `COPY_TICKS_INFO`:
   - Run A: `from_msc=1794542858000`, `to_msc=1794545864000` (13 Nov 2026 04:07:38–04:57:44 GMT).
   - Run B: `from_msc=1794555194000`, `to_msc=1794556341000` (13 Nov 2026 07:33:14–07:52:21 GMT).
2. Reconcile timestamps, ordering, flags, duplicates and missing records against each raw quote CSV; specifically resolve the **54** flag/visible-price discrepancies.
3. Upload the unedited MT5 Experts logs covering startup, warm-up, ARMED transition, heartbeats and stop.
4. Supply the exact v0.3 EA/exporter/native-test source revision and preserve the exact compiled EX5 used for these runs; record its SHA-256 against build ID `STR1_OBSERVER_0.3.0`.
5. Record the MetaEditor/compiler build and retain full compile transcripts.
6. Correct the next preset's session input to `LONDON` and record the session convention. Capture 45–60 minutes after ARMED within the selected window: 08:00–11:00 WAT for the ICT London Kill Zone on this date, or from 09:00 WAT for conventional post-open London spot-session coverage.
7. Keep MT5 Algo Trading OFF and “Allow Algo Trading” unchecked. This remains an observer-only DEMO test.

## Privacy

The NativeTest screenshot in this folder visibly includes the demo-account login identifier in the MT5 title bar. Keep this repository private and do not share the original screenshot externally. Create a redacted copy first if wider distribution is necessary. The reviewed CSV snapshots do not contain account-login or credential fields.

See `TickScalper/STR1_v0.3.0/AUDIT_REVIEW_2026-11-13.md` and `INDEPENDENT_RECHECK_2026-11-13.md` for detailed analysis.
