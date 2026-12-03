# Strategy-to-Execution Contract v0.1.0

**Purpose:** a stable, versioned boundary so STR-01, STR-02 and subsequent STR modules can share one broker/risk/execution implementation. This is an interface contract, not a claim that all components are implemented.

## Architectural rule

A strategy decides whether an opportunity exists and emits a TradeIntent. It does not call OrderSend, CTrade, PositionClose or broker-specific order APIs. A central risk gate validates and sizes the intent. A shared execution adapter owns request creation, submission, transaction reconciliation, protective orders, position state and execution telemetry.

Do not build a large generic framework before the first Tickmill DEMO order lifecycle is proven. The one-shot DEMO harness validates the thin execution path first; extract reusable components only after the MT5 compile and the first BUY/SELL round trips pass.

## Versioned contracts

### 1. TradeIntent

Required fields:
- intent_id: globally unique deterministic idempotency identifier.
- strategy_id and strategy_version.
- instrument_profile_id, broker_profile_id, account_mode and exact symbol.
- side: BUY or SELL.
- order_type and time_in_force.
- created_at, source_quote_time_msc and expires_at.
- reference_bid, reference_ask and intended executable side/price.
- proposed_stop_price and optional take_profit_price.
- max_risk_account_currency and cost_model_id.
- signal_id, feature_window_id and parameter_set_hash.
- strategy_reason and machine-readable gate outputs.

A repeated intent_id must not create a second order. Expired or incomplete intents are rejected.

### 2. RiskDecision

Required fields:
- intent_id and decision_id.
- ALLOW or DENY plus reason codes.
- approved_volume, risk_budget_currency and calculated_stop_loss_currency.
- commission_reserve, slippage_reserve and other_cost_reserve.
- margin_required, free_margin_before/after and margin_use_percent.
- existing/pending/unconfirmed exposure and portfolio reservation.
- quote_age, spread, stops/freeze constraints and broker activity-limit result.
- risk_policy_version and decision timestamp.

Volume is rounded down to the broker step. If broker minimum volume exceeds the risk budget, deny. Unknown order outcomes retain a risk reservation until reconciled; they are never retried blindly.

### 3. OrderRequest

Required fields:
- client_order_id, intent_id, decision_id and idempotency key.
- exact broker/account/profile/symbol identity.
- side, order type, volume, price/deviation and fill policy.
- initial server-side SL and optional TP.
- magic number, time-in-force and broker-safe comment.
- submission timestamp and source quote timestamp.

No market entry is sent unless the RiskDecision is ALLOW and the protective-stop policy is satisfied.

### 4. ExecutionReport

Required fields:
- client_order_id, intent_id, request retcode/comment and server acknowledgement.
- order ticket, every deal ticket, position identifier/ticket.
- requested and filled volume, fill count and weighted average fill price.
- requested/reference quote and signed/adverse slippage.
- commission, swap, realised P&L and account currency.
- OrderCheck duration, OrderSend call duration, first transaction callback, one-second position-poll detection interval and close timings.
- terminal ping sample, execution mode, fill mode and terminal build.
- final lifecycle state: REJECTED, UNKNOWN, PARTIAL, FILLED, PROTECTED, CLOSING, FLAT or MANUAL_INTERVENTION_REQUIRED.

OrderSend/OrderSendAsync return values are not treated as a final fill. Account positions, orders, history and OnTradeTransaction events must be reconciled.

### 5. PositionSnapshot

Required fields:
- account/broker profile, symbol, position identifier/ticket and ownership/magic.
- strategy attribution and originating intent/order IDs.
- netting/hedging mode, side, volume, average entry price.
- current SL/TP, floating P&L, margin and age.
- last reconciliation timestamp and protection status.

### 6. ExecutionEvent

Append-only event envelope:
- event_id, monotonically increasing event_sequence, event_type, event_time_server and local_monotonic_us.
- pseudonymous tester_id and run_id.
- account/broker/symbol/build/schema/run identity.
- intent/order/deal/position identifiers.
- state_before/state_after, source and reason code.
- raw broker retcode/comment plus normalized outcome.

Preserve raw broker responses. Never rewrite an inconvenient event into a clean success.

## Shared Risk Governor

The governor is account-level, not strategy-level. It must include:
- per-trade risk and minimum-volume feasibility.
- total open, pending, reserved and unknown-request exposure.
- correlated symbol/strategy concentration.
- margin/free-margin ceilings and leverage context.
- daily loss, equity drawdown and emergency circuit breakers.
- broker activity/request limits and conservative throttling.
- ownership, idempotency and restart reconciliation.

A strategy cannot override a deny decision or bypass the master kill switch.

## Delivery sequence

| Stage | Deliverable | Exit criterion |
| --- | --- | --- |
| E0 | One-shot Tickmill DEMO harness | Compile + negative tests + supervised BUY and SELL lifecycle reconciled |
| E1 | Reusable MT5 execution adapter | Request, fill, position, stop and close state machine; restart/unknown outcome tests |
| E2 | Shared risk governor | Volume, margin, exposure reservations, kill switch and account-wide tests |
| E3 | STR-01 integration | Strategy emits TradeIntent only; demo test with frozen parameters |
| E4 | STR-02 integration | Same adapter and risk layer; no duplicated broker-specific code |
| E5 | Later strategies | Contract compatibility tests and independent strategy acceptance |

## Strategy separation

STR-01 short-horizon tick momentum and STR-02 session-conditioned/intraday momentum are independent strategy modules. They can share validated market features and the execution contracts, but must keep their own:
- signal definitions and parameter registries.
- feature/market-regime requirements.
- entry and exit logic.
- research, calibration and out-of-sample evidence.
- strategy-specific risk contribution and attribution.

Do not allow a new STR to inherit STR-01 thresholds or claim STR-01's evidence as its own.

## Telemetry and interpretation

Record quote and server timestamps separately from local monotonic timings. Distinguish:
- terminal-reported ping;
- request API call duration;
- first trade-transaction callback;
- final-fill/position-confirmation interval;
- close API duration and close-deal callback.

These client-observed values are not pure one-way network latency, broker matching-engine time or guaranteed LP execution time. Demo fills are not proof of live slippage/liquidity.

## Current implementation status — 3 December 2026

- **E0 one-shot DEMO harness / E1-E2 execution and risk core:** PR [#14](https://github.com/Flux-web3/TickScalper/pull/14) remains open and unmerged. Latest native build: CI [run 47035097393](https://github.com/Flux-web3/TickScalper/actions/runs/47035097393), artifact [15684937534](https://github.com/Flux-web3/TickScalper/actions/runs/47035097393/artifacts/15684937534), source revision `36de6edc3c82c2610dbe0835b2888d65a6b640b1`. Policy tests: E0 52/52, allowlist 5/5 and E1/E2 81/81 — **138/138 total**. MetaEditor 5.0.0.6368 compiled E0 and E1/E2 with 0 errors / 0 warnings; 13/13 manifest entries were verified. E0 EX5 SHA-256: `1E222146DBFFCB1B3480E46BC5475B278C2973B97C495EECDACAF904A28B265F`.
- **E3 Integrated DEMO Observer:** PR [#18](https://github.com/Flux-web3/TickScalper/pull/18) remains draft, open and unmerged. Source commit `2bdeb23a71d0dc15166219e09c7de92b4ebd71e4`; source-policy 120/120, MetaEditor 5/5 at 0 errors / 0 warnings, 38/38 manifest entries verified. It is a read-only observer and its bridge does not call E1/E2.
- **Owner-terminal validation:** the newly allowlisted E0 build has not passed owner-terminal preflight/pass-reject checks; the prior 20 November preflight used a different unbound binary. E0 paired BUY/SELL lifecycle and E1/E2 ledger/restart/concurrency/risk runtime remain NOT RUN for the new allowlisted build. E3 EURUSD/XAUUSD captures, bridge runtime and chronological replay are also pending.
- **Strategy and release boundary:** STR-01 is not yet integrated into a submission-capable execution EA. Strategy replay, calibration, executable costs/net edge and protective exits remain unfinished. LIVE use, profitability claims and community trading distribution remain NOT APPROVED.
- The native E1/E2 compile probe is a no-trade script, not a standalone trading EA. Source-policy tests and compilation do not establish broker runtime or trading performance.
