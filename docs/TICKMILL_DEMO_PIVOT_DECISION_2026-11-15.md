# TickScalper — Tickmill DEMO pivot and two-workstream decision

**Decision date:** 15 November 2026  
**Disposition:** Owner-directed development pivot; implementation work in progress  
**Primary broker for future validation/live intent:** Tickmill  
**Active test environment:** Tickmill MT5 DEMO  
**Live trading:** Not approved; a capped Tickmill LIVE micro-execution pilot remains mandatory after all prior gates pass.

## 1. Corrected factual record

The project owner confirms that the STR-01 v0.4.0 observer was **never run on Exness DEMO**. No v0.4.0 Exness runtime capture, session, export, or broker-execution result exists. Any old document wording that presented Exness DEMO runtime testing as an actual v0.4.0 activity is incorrect and must be corrected.

The v0.3.0 Exness DEMO runs (A, B and C), their historical exports, logs and reconciliation findings are genuine historical evidence. They remain immutable and must not be deleted or relabelled as Tickmill evidence.

The existing `feature/str01-v0.4.0` source candidate was scoped to Exness DEMO but was not run. It remains preserved as its historical source candidate. Its useful connection-aware collection, frozen-range recovery, recursive millisecond splitting, bounded buffers, cursor checks, and data-quality telemetry are reused as engineering inputs for the Tickmill-targeted successor. Static source review is not a compile or runtime result.

## 2. New active source candidate

A separate successor branch is being used:

- Branch: `feature/str01-v0.4.1-tickmill-demo`
- Build identity: `STR1_OBSERVER_0.4.1_TICKMILL_DEMO`
- Mode: read-only observer/exporter; no order or position APIs
- Broker scope: Tickmill MT5 DEMO only
- Initial instrument: EURUSD family; exact broker suffix must be recorded
- Broker/account profile: requires explicit Tickmill DEMO selection, exact company identity match, and exact `ACCOUNT_SERVER` pin
- No REAL, CONTEST, unselected or unknown profile is accepted
- The CSV field structure is unchanged from schema 4.0; a new build ID distinguishes the Tickmill-targeted candidate

The source directory retains its v0.4.0 lineage path because it is derived from that source snapshot. The build identity and successor branch are authoritative for the new candidate. This path-layout note must not be mistaken for an Exness runtime dataset.

## 3. Workstream A — STR-01 strategy specification v0.1.0

Deliver a testable research specification for short-horizon tick-momentum / directional continuation:

1. Define accepted quote data and feature formulas.
2. Define BUY, SELL and FLAT direction conditions.
3. Define conjunctive data-quality, spread, volatility, session, expected-edge, stop and portfolio-risk gates.
4. Define executable Bid/Ask entry and exit conventions.
5. Define a versioned protective-stop and exit framework.
6. Create a parameter registry; unresolved numeric parameters remain blank and block execution.
7. Define the strategy-intent interface for the central execution engine.
8. Define deterministic replay, chronological train/validation/untouched holdout, cost stress, multiple-testing controls and acceptance evidence.

The first strategy baseline is EURUSD on Tickmill DEMO. XAUUSD must receive separate profile, cost, calibration and release validation.

## 4. Workstream B — Tickmill DEMO observer successor

Reuse and adapt the v0.4 recovery work:

1. Pin the exact Tickmill DEMO company/server/account metadata and symbol.
2. Capture raw accepted ticks and MT5 callbacks as separate telemetry streams.
3. Track connection, symbol synchronization, quote freshness, gaps and collector recovery.
4. Keep the frozen-range recovery, millisecond-safe splitting, bounded buffers and cursor-prefix reconciliation.
5. Export exact historical ranges and reconcile every interval.
6. Preserve original flags and quote values; anomaly labels must not rewrite source data.
7. Bind each run to build ID, source revision, config hash, terminal/compiler build and broker profile.
8. Remain read-only. The MT5 Algo Trading switch must remain OFF and the EA's Allow Algo Trading setting unchecked.

## 5. Promotion route

1. Complete source review, MetaEditor compile and MT5 native tests for the Tickmill observer.
2. Validate normal and fault-injected observation/recovery in Tickmill DEMO.
3. Freeze STR-01's numeric rule set using Tickmill data and an untouched chronological holdout.
4. Build the central execution, risk and position-management layer separately from strategy logic.
5. Validate STR-01 in Tickmill DEMO with order-state, protection, restart, rejection and duplicate-order tests.
6. Verify the exact Tickmill contracting entity, account type, symbol availability, EA permission and broker activity limits.
7. Conduct a controlled minimum-size Tickmill LIVE execution pilot after explicit owner approval.
8. Roll out controlled live trading only after per-instrument strategy, execution, portfolio-risk and operational gates pass.

Tickmill DEMO is simulated and cannot establish the live slippage distribution. The live micro-pilot is mandatory for execution-quality evidence; it is not a profitability guarantee.

## 6. Non-goals and safety boundaries

- No new Exness v0.4 data collection or Exness v0.4 runtime test.
- No rewriting, deleting or relabelling the historical v0.3 Exness evidence.
- No use of the Exness-specific v0.4 source as a Tickmill build without the successor's broker-profile checks.
- No live orders from the observer.
- No live trading while strategy thresholds, expected net edge, stops, risk limits or broker profile remain unapproved.
- No claim of profitability based solely on historical, demo, or simulated fills.

## 7. Current blockers

- Exact Tickmill company string, contracting entity, server, account type and exact EURUSD symbol suffix must be captured from the user's Tickmill DEMO terminal.
- MetaEditor compile and native MT5 tests have not been run on the Tickmill successor.
- No Tickmill runtime observer data has yet been collected.
- STR-01 numeric thresholds and stop/exit coefficients remain uncalibrated.
- No strategy replay, Tickmill out-of-sample profitability report or live execution evidence exists.
