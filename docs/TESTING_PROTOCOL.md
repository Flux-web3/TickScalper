## E0 source-policy status update — 18 November 2026, 12:22 WAT

The current Draft PR #10 branch head is `cf7813b960b6450fc5a6f5860754fd89ba6337e2`; its MQL5 harness source blob remains `2e22bd15fafb3bafd57829901213fcdb33e64351` and source-policy test blob remains `9a6fad92feaabeb4d075064a16c9474d40e41227`. The latest two commits after the test run are documentation-only; the code and test blobs are unchanged from the tested commit `4df50389a4cfd5f925ad9e8dfe571963f2e3d85a`.

GitHub Actions [Run 44318136463](https://github.com/Flux-web3/TickScalper/actions/runs/44318136463) completed successfully on the exact tested code commit: Python `compileall` passed and **49/49 source-policy regression tests passed**. The suite includes DEMO/server/tester guards, unarmed metadata-only preflight, armed risk/cost controls, EURUSD/XAUUSD, FOK execution-mode policy, initial SL, one-shot OrderSend, OrderCheck retcode, timers/deadline, position ID and full-history reconciliation, order/close retcodes, pending-order rejection, complete symbol/account evidence, timing telemetry and EA-removal escalation for any symbol exposure or unresolved request/close state.

This does **not** mean the MQL5 code is compiled. MetaEditor compilation, EX5 binary and SHA-256, native MT5 test, Tickmill DEMO runtime, paired EURUSD/XAUUSD BUY/SELL runs and broker evidence are still **NOT RUN**. Do not install, arm or distribute this candidate. Community distribution remains closed.

Unarmed metadata-only preflight can record company/server/tester identity and exact symbol contract before trade risk inputs are supplied. Trade risk, stop/spread, commission/fee/slippage and FOK constraints remain mandatory in the armed path. A final PASS requires complete position history and zero pending orders of any Magic Number on the tested symbol.

# Current test-track separation and execution-first decision — 18 November 2026

This protocol is the older read-only observer protocol below. The current project has two separate test tracks:

- **Observer / historical-data track:** the v0.4.2 observer candidate remains read-only and is handled separately in [Draft PR #8](https://github.com/Flux-web3/TickScalper/pull/8). Keep MT5 Algo Trading OFF and “Allow Algo Trading” unchecked for the observer. It never places, modifies or closes trades.
- **Mechanical DEMO execution track:** the separate one-shot harness is maintained in [Draft PR #10](https://github.com/Flux-web3/TickScalper/pull/10). It is restricted to Tickmill-Demo, refuses the Strategy Tester and LIVE account modes, and is still source-only: no MetaEditor compile, EX5, MT5 runtime or broker order evidence exists yet. It must not be installed, armed or sent to testers until compile, static review and negative preflight acceptance pass.

The initial DEMO test uses two independent chart instances at the same time: EURUSD and XAUUSD. Each must have its own pseudonymous Tester ID, unique Run ID and Magic Number, exact Market Watch symbol (including suffix), instrument-specific risk/cost/stop/spread inputs and separate evidence. Complete paired BUY and paired SELL rounds; the orders may trigger on different ticks and are not an atomic hedge. The current harness uses FOK-only entry, a 0.01-lot hard cap, explicit account-currency risk and cost inputs, initial server-side SL, a per-instance 2.0% margin-use limit and manual reconciliation of combined pair exposure until the account-level governor exists.

The mandatory new-tester registration URL and the complete Tickmill DEMO registration/login/upload process are in [Community Tester Onboarding — Tickmill DEMO / EURUSD + XAUUSD](COMMUNITY_TESTER_ONBOARDING_TICKMILL_IB.md). The exact IB link is mandatory for new community registrations. Community distribution and all armed tester orders remain blocked until the owner releases a compiled, hashed package with version-specific instructions.

Historical Strategy Tester coverage, read-only observer flag review and long-range market-data work continue in parallel. Do not make historical profitability or live-execution claims from the execution harness or DEMO fills.

---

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
