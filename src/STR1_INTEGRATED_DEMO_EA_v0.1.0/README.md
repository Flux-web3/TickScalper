# STR-01 Integrated DEMO EA — E3 bridge v0.1.0

**Build scope:** runnable, read-only Tickmill DEMO Expert Advisor with loss-aware quote collection, STR-01 candidate evaluation and held TradeIntent evidence.  
**Order submission:** hard-disabled. This build cannot open, modify or close broker positions.  
**PR:** #18 — draft and unmerged.  
**Instruments:** Tickmill DEMO EURUSD and XAUUSD. The read-only collector can run before STR-01 profile calibration; exact symbol and owner-assigned instrument profile IDs become mandatory only when research candidate evaluation is enabled.

## Architecture

The EA is based on the project's existing STR-01 v0.4.2 observer. It reuses its CopyTicksRange collector, active-millisecond quote cursor/reconciliation, warm-up/priming, tick-flag/value quality checks, bounded queues, run identity, polling/recovery logic, symbol metadata snapshot, telemetry streams and final reconciliation.

The candidate module reuses the existing tick-momentum directional gates. It adds hard checks for exact broker/instrument/symbol identity, source run and quote sequence, distinct OnTick-callback and collector-committed quote ages, a qualifying Bid/Ask OnTick callback after `CAPTURE_ARMED`, confirmed OS time synchronisation for the owner-approved broker-server-time session window, volatility bounds/approval, tick-flag review, collector integrity, existing symbol position/pending-order state, an unexpired local held intent and cooldown. A held intent blocks a second local preparation until expiry; a stale callback or collector quote invalidates it immediately. The session window uses a half-open [start,end) interval, supports crossing midnight, and is never inferred from the session label; the owner supplies the broker-server hours and must revise them when server DST changes.

When an approved directional candidate passes the strategy review gates, the E3 bridge maps it to the existing E1/E2 STR1_TradeIntent contract. It requires:
- Parameter-set, expected-net-edge and protective-exit model approvals.
- Connected terminal on the exact Tickmill-Demo account; profile and symbol must match.
- Owner-approved risk inputs and a named execution cost model.
- Positive Magic Number, lot volume between 0 and 0.01, account-currency risk ceiling, tick-aligned stop and optional target, spread/quote-age limits and a short-lived intent expiry.

The EA writes candidate, approval, intent and rejection state into the versioned feature telemetry. Prepared intents are marked PREPARED_HELD and explicitly submit=false. A per-symbol temporary terminal lease is acquired with an atomic compare-and-set and a run-specific token. Release is also compare-and-set against that token; an old chart cannot clear a successor lease and the shared variable is not deleted during release. If the lease disappears during acquisition, the new chart fails closed rather than recreating a possibly still-owned lock.

## Fail-closed defaults

Signal evaluation, parameter/model approvals, tick-flag review, session/regime confirmation, owner-risk approval and cost-model approval all default to false. Session start/end hours default to 00:00/00:00, which is an invalid zero-length window; both the confirmation flag and a non-empty current server-time window are required. When signal evaluation is false, the EA can collect DEMO ticks with instrument-profile and expected-symbol inputs left blank; the output explicitly labels that capture DATA_ONLY_UNBOUND. Enabling candidate evaluation requires both fields to be assigned and matched. Instrument profile, exact symbol, parameter-set identity and model references are mandatory. Empty or uncalibrated values cannot produce a candidate/intent. The bridge independently checks the account trade mode and terminal connection, and submission is compile-time false.

## Files

- MQL5/Experts/STR1_IntegratedDemoObserver.mq5 — runnable Expert Advisor; read-only market observer and intent journal.
- MQL5/Include/STR1/Integration/STR1_CandidateTradeIntentBridge.mqh — candidate-to-TradeIntent mapping.
- MQL5/Include/STR1/Strategy/STR1_TickMomentumCandidate.mqh — approved candidate layer.
- MQL5/Include/STR1/Execution/STR1_ExecutionContracts.mqh — unchanged E1/E2 intent contract.
- MQL5/Include/TickScalper/ — pinned data-collection, cursor, feature, strategy and telemetry dependencies.
- MQL5/Scripts/STR1_IntegratedDemo_CompileProbe.mq5 — synthetic bridge probe only.
- tests/test_integrated_demo_source_policy.py — source-level non-submission and dependency regression tests.

## Acceptance sequence

1. Run all Python suites and compile E0, E1/E2, candidate, E3 bridge probe and the actual Integrated DEMO EA with native MetaEditor at 0 errors / 0 warnings.
2. Reconcile package manifest SHA-256 values, EX5 hashes, source branch head SHA and CI checked-out SHA.
3. In an isolated Tickmill-Demo terminal, attach the Expert Advisor separately to EURUSD and XAUUSD. Keep InpEvaluateResearchSignals=false for the initial data-capture run; exact instrument-profile and expected-symbol inputs may remain blank in this mode. Confirm the DATA_ONLY_UNBOUND marker, clean collector priming and no order/deal/position tickets.
4. Configure owner-approved research-only parameter and data-quality references only after profile review. Exercise synthetic tests and captured-data replay first; the owner-terminal E3 run must retain the exact EX5 SHA-256 and source branch SHA.
5. Validate candidate generation and held-intent telemetry on matched DEMO market data. Do not treat a prepared intent as central-risk approval or an order.
6. Complete E0 negative-preflight and supervised BUY/SELL server-side SL/close/History lifecycle tests.
7. Complete E1/E2 terminal ledger, restart/crash, concurrency, duplicate, risk-boundary and HALT/CLEAR runtime tests.
8. Complete Tickmill DEMO EURUSD/XAUUSD replay, executable-side cost/net-edge assessment and a validated protective-exit model.
9. Only after every preceding gate passes, separately review a submission-capable integration that invokes E2 then E1. No flag or input in this build can unlock order routing.

## Explicit non-claims

This is not a backtested or profitable strategy, not a trade-enabled EA, not LIVE-approved and not suitable for community distribution. A clean compile and synthetic test do not prove broker execution, fills, slippage, strategy edge or expectancy.
