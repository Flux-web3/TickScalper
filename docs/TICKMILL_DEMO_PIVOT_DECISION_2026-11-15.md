# TickScalper — Tickmill DEMO pivot and two-workstream decision (amended for read-only LIVE observation)

**Decision date:** 15 November 2026  
**Disposition:** Owner-directed development pivot; implementation work in progress  
**Primary broker for future validation/live intent:** Tickmill  
**Active trading-test environment:** Tickmill MT5 DEMO  
**Read-only data environments:** Tickmill MT5 DEMO or LIVE, explicitly selected  
**Live trading:** Not approved; a capped Tickmill LIVE micro-execution pilot remains mandatory after all prior gates pass.

## Owner clarification — LIVE-first data collection; DEMO remains supported

The owner clarifies that **Tickmill LIVE is the primary environment for the current read-only observer's project data collection**. Both explicit account profiles remain active in the v0.4.1 source: `TICKMILL_LIVE` must match `ACCOUNT_TRADE_MODE_REAL`, and `TICKMILL_DEMO` must match `ACCOUNT_TRADE_MODE_DEMO`.

DEMO is not removed or disabled. It remains optional for separately labelled community captures where LIVE access is inappropriate and for future demo order-execution tests with a separate trade-capable build. LIVE/DEMO quote datasets must remain distinct. This operational priority does not change the observer's read-only boundary or approve live trading.

The earlier DEMO-primary wording in this decision remains part of the historical strategy-order-testing route, not the current read-only data-collection priority. For current tester steps, follow [the LIVE-first testing protocol](TESTING_PROTOCOL.md).

## 1. Corrected factual record

The project owner confirms that the STR-01 v0.4.0 observer was **never run on Exness DEMO**. No v0.4.0 Exness runtime capture, session, export, or broker-execution result exists. Any old document wording that presented Exness DEMO runtime testing as an actual v0.4.0 activity is incorrect and must be corrected.

The v0.3.0 Exness DEMO runs (A, B and C), their historical exports, logs and reconciliation findings are genuine historical evidence. They remain immutable and must not be deleted or relabelled as Tickmill evidence.

The existing `feature/str01-v0.4.0` source candidate was scoped to Exness DEMO but was not run. It remains preserved as its historical source candidate. Its useful connection-aware collection, frozen-range recovery, recursive millisecond splitting, bounded buffers, cursor checks, and data-quality telemetry are reused as engineering inputs for the Tickmill-targeted successor. Static source review is not a compile or runtime result.

## 2. New active source candidate

A separate successor branch is being used:

- Branch: `feature/str01-v0.4.1-tickmill-demo`
- Build identity: `STR1_OBSERVER_0.4.1_TICKMILL_READONLY`
- Mode: read-only observer/exporter; no order or position APIs
- Broker scope: Tickmill MT5 DEMO or LIVE for read-only observation; exact profile selection required
- Initial instrument: EURUSD family; exact broker suffix must be recorded
- Broker/account profile: requires explicit `TICKMILL_DEMO` or `TICKMILL_LIVE` selection, matching account mode, exact company identity match, and exact `ACCOUNT_SERVER` pin
- `TICKMILL_DEMO` requires `ACCOUNT_TRADE_MODE_DEMO`; `TICKMILL_LIVE` requires `ACCOUNT_TRADE_MODE_REAL`; CONTEST, unselected and unknown profiles are rejected
- Schema is `STR1_SCHEMA_4.1`; the feature stream records total lookback horizon separately from adjacent-tick gap.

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

The strategy order-testing baseline is EURUSD on Tickmill DEMO. Read-only quote-data research may use separately labelled Tickmill DEMO and LIVE captures; preserve those datasets independently. XAUUSD must receive separate profile, cost, calibration and release validation.

## 4. Workstream B — Tickmill DEMO/LIVE read-only observer successor

Reuse and adapt the v0.4 recovery work:

1. Pin the exact Tickmill company/server/account-mode metadata and symbol; explicitly select DEMO or LIVE.
2. Capture raw accepted ticks and MT5 callbacks as separate telemetry streams from either DEMO or LIVE; keep profile-specific files/data separate.
3. Track connection, symbol synchronization, quote freshness, gaps and collector recovery.
4. Keep the frozen-range recovery, millisecond-safe splitting, bounded buffers and cursor-prefix reconciliation.
5. Export exact historical ranges and reconcile every interval.
6. Preserve original flags and quote values; anomaly labels must not rewrite source data.
7. Bind each run to build ID, source revision, config hash, terminal/compiler build and broker profile.
8. Remain read-only. The MT5 Algo Trading switch must remain OFF and the EA's Allow Algo Trading setting unchecked.

## 5. Promotion route

1. Complete source review, MetaEditor compile and MT5 native tests for the Tickmill observer.
2. Validate normal capture and controlled fault-injected recovery in Tickmill DEMO; collect normal LIVE data without deliberately disrupting a LIVE terminal.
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

- Exact Tickmill company string, contracting entity, server, actual account mode, account type and EURUSD symbol suffix must be captured from the selected Tickmill DEMO or LIVE terminal.
- MetaEditor compile and native MT5 tests have not been run on the Tickmill successor.
- No Tickmill DEMO or LIVE runtime observer data has yet been collected.
- STR-01 numeric thresholds and stop/exit coefficients remain uncalibrated.
- No strategy replay, Tickmill out-of-sample profitability report or live execution evidence exists.


## 8. Owner amendment — allow LIVE account for read-only data collection

The initial v0.4.1 broker-profile design restricted the observer to Tickmill DEMO. The owner has clarified that the current application is a read-only market-data observer and does not place or manage trades. That DEMO-only restriction is superseded for this observer only.

The active profile selector exposes:
- `TICKMILL_DEMO`: requires actual `ACCOUNT_TRADE_MODE_DEMO`.
- `TICKMILL_LIVE`: requires actual `ACCOUNT_TRADE_MODE_REAL`.

The operator must select one explicitly. The default remains `UNSELECTED`; the observer never guesses or silently switches profile. Both profiles require exact, byte-for-byte `ACCOUNT_COMPANY` and `ACCOUNT_SERVER` pins, the Tickmill brand-token check and the EURUSD-family symbol gate. A mismatched profile/account mode, CONTEST account, unknown profile or wrong company/server fails closed. The historical exporter uses the same profile validator and now verifies the source `raw_quotes.csv` header plus all 11 identity fields (build/schema/run/tester/profile/company/server/account mode/symbol/profile ID/config ID) before creating export files. It derives the source filename from the selected profile, tester ID and run ID; cross-profile source pairing fails closed.

**This amendment permits LIVE market-data observation, not LIVE trading.** The observer and exporter remain read-only. The EA and exporter contain no order placement, modification, cancellation or position-management APIs. MT5 Algo Trading must remain OFF and the EA's Allow Algo Trading setting unchecked. The account trade-permission flags and terminal AutoTrading flag are recorded in the snapshot for audit, but they do not gate quote collection.

DEMO and LIVE observations must be kept as separate datasets with their exact profile, account mode, company, server, symbol, account-type label and run provenance. Tickmill states that demo trading conditions are the same but demo price updates may differ from live, and demo does not reproduce slippage. A LIVE observer therefore supplies useful live-account quote data, but does not provide fill or slippage evidence because it sends no orders. See [Tickmill's demo/live comparison](https://www.tickmill.com/about/faq/are-trading-conditions-the-same-on-my-demo-and-live-accounts).

The future trade-capable strategy remains DEMO-first for order-state, stop/exit, rejection, restart and risk-control testing. A controlled LIVE execution pilot is a later, separate gate requiring calibrated strategy, broker permission, execution and risk approval plus the owner's explicit authorization.
