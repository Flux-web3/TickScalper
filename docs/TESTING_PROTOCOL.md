# STR-01 — Current testing and release protocol

**Status date:** 15 November 2026  
**Build:** `STR1_OBSERVER_0.4.1_TICKMILL_READONLY`  
**Schema:** `STR1_SCHEMA_4.1`  
**Branch:** [`feature/str01-v0.4.1-tickmill-demo`](https://github.com/Flux-web3/TickScalper/tree/feature/str01-v0.4.1-tickmill-demo)  
**Instrument:** Tickmill EURUSD family; record the exact symbol and suffix  
**Mode:** Read-only observer; no order or position execution

## 1. Account policy — LIVE first, DEMO retained

The primary project data-collection environment is **Tickmill LIVE**. Use `TICKMILL_LIVE` for owner-led captures and the primary quote dataset; it requires actual `ACCOUNT_TRADE_MODE_REAL`.

**Tickmill DEMO remains an active, supported profile.** Use `TICKMILL_DEMO` only when a separately labelled DEMO sample is needed, where a community tester should not connect to a LIVE account, or for later demo order-execution testing with a separate trade-capable build. It requires actual `ACCOUNT_TRADE_MODE_DEMO`.

Neither profile is removed or deprecated. The operator must select the matching profile explicitly; default `UNSELECTED` fails closed. Keep DEMO and LIVE datasets separate and identifiable. Do not mix them into a single calibration sample without a documented comparison design.

The observer is read-only. LIVE selection collects live-account quotes and local telemetry only; it does not provide fills, slippage or order-latency evidence. Keep MT5 Algo Trading OFF and the EA's Allow Algo Trading unchecked.

## 2. Release gates — currently not complete

The source has passed a static source/schema audit. The following v0.4.1 gates remain **NOT RUN**:

1. Compile `TickScalper_STR1.mq5`, `STR1_CopyTicksRange_Export.mq5` and `STR1_NativeTests.mq5` separately in MetaEditor; each must show zero errors and zero warnings.
2. Run `STR1_NativeTests` using synthetic fixtures; require 170 passed and 0 failed across 21 invoked test functions. Preserve the full Experts output.
3. Verify the exact Tickmill company, server, account mode and EURUSD symbol in the selected terminal.
4. Complete a smoke capture and validate file creation, schemas, flushes and clean shutdown.
5. Record the source commit, build/schema IDs, terminal build, compiler build, configuration hash and EX5 SHA-256.

Do not install, run or distribute the current source candidate until these gates pass and the owner approves the tester build. Static audit results do not prove compilation or runtime operation.

## 3. Tickmill account preflight

Before attaching the approved EA, record the following from the connected terminal:

- Exact `ACCOUNT_COMPANY` and `ACCOUNT_SERVER`; copy them byte-for-byte into `InpExpectedCompany` and `InpExpectedServer`.
- Actual account mode, which must match the explicit profile.
- Actual account-type label, account currency, margin mode and leverage.
- Exact EURUSD Market Watch symbol including suffix; point, digits, tick size/value, contract size, volume limits/step, stop/freeze levels, execution/filling mode and session schedule.
- Terminal and MetaEditor/compiler build.
- Pseudonymous Tester ID, session label, PC timezone and OS time-sync status.

Company/server comparisons are case- and whitespace-sensitive. Do not guess, normalise or bypass a failed identity gate. Never upload account credentials, login IDs, passwords or identity documents; redact personal/account identifiers from shared logs and screenshots.

## 4. LIVE-first data capture

After the release gates pass:

1. Connect MT5 to the intended Tickmill LIVE account and open the exact EURUSD symbol.
2. Attach the observer and set `InpBrokerProfile=TICKMILL_LIVE`. Enter the exact company/server pins and required tester/session/time metadata.
3. Keep MT5 Algo Trading OFF and Allow Algo Trading unchecked. Confirm the initialization log shows the correct LIVE profile and the observer reaches ARMED.
4. Perform a short smoke capture. Verify expected files, headers, schema, queue counters and write status.
5. If the smoke capture is sound, collect an uninterrupted 45–60 minute run after ARMED.
6. Stop cleanly. Preserve the Experts log and verify final status, flush outcome, counters, overflow, write failures and summary completeness. A failed or incomplete run is not PASS.

Do not deliberately interrupt a LIVE terminal for fault injection. Record naturally occurring LIVE interruptions. Use DEMO or synthetic native fixtures for any required forced disconnect/reconnect test.

## 5. Optional DEMO/community data capture

DEMO is supported, not removed. A community tester may use the approved build on Tickmill DEMO instead of attaching it to a LIVE account. Use `InpBrokerProfile=TICKMILL_DEMO`, verify actual DEMO mode and exact company/server pins, and preserve the capture as a separate DEMO dataset.

Community participation is subject to the same compile/native-test and owner-release gates. Do not send an unapproved source candidate to testers. DEMO data must never be relabelled as LIVE data.

When trade-capable functionality is developed, demo order-execution validation will be a separate stage. The current observer cannot place orders.

## 6. CopyTicksRange export and reconciliation

Export only after the matching observer run has stopped cleanly.

1. Use the same profile, company/server pins, Tester ID and source Run ID as the raw capture.
2. Set the exact `InpFromMsc` and `InpToMsc` interval in milliseconds.
3. Keep exporter `InpSourceFolder` equal to the EA's `InpOutputFolder`. Their defaults are aligned; if one is changed, update the other to match.
4. The exporter constructs the source filename from profile, Tester ID and Run ID. Before it creates export files, it checks the 36-field raw header and compares 11 identity fields in the first source data row with the selected build, schema, run, tester, profile, company, server, account mode, symbol, profile ID and config ID. A mismatch or missing source file must stop the export.
5. Use a unique output ID; never overwrite prior output.
6. Reconcile the full requested interval: timestamps, first/last time, duplicates, gaps, row counts, flags, Bid, Ask, Last, Volume and VolumeReal. Review chunk status, API errors, retries and incomplete reasons.

Preserve original source values. Do not delete or rewrite inconvenient records. A partial export is INCOMPLETE, not PASS.

## 7. Evidence package

Keep one folder per tester and run. Include:

- tester ID, Run ID, profile and actual account mode;
- exact company, server, symbol/suffix, account type and session metadata;
- source commit, build ID, schema, configuration hash, terminal/compiler builds and EX5 SHA-256;
- raw quotes, callbacks, polls, events, features, snapshot and run summary;
- exported ticks, chunk ledger, exporter summary and independent reconciliation;
- complete Experts log, MetaEditor compile output and native-test output.

Upload original, unedited evidence to the assigned project location. Redact account identifiers and never include credentials. Report failed or incomplete results as BLOCKED or INCOMPLETE.

## 8. Boundaries and later execution testing

The observer has no order placement, modification, cancellation or position-management functionality. Do not use it for trade-execution tests or infer execution quality from quote observation.

Future trade-capable strategy validation, DEMO order execution, live micro-execution and portfolio-risk approval are separate project stages with their own code, evidence and owner approval. The current observer remains read-only on both account profiles.

**Related specifications:** [STR-01 Strategy Specification](STR01_STRATEGY_SPECIFICATION_v0.1.0.md) · [v0.4.1 Tickmill Observer Specification](V0.4.1_TICKMILL_DEMO_OBSERVER_SPEC_2026-11-15.md) · [Static Source Audit](../src/STR1_v0.4.1/STATIC_SOURCE_AUDIT_2026-11-15.md)
