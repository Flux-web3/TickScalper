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

## Current implementation status — 20 November 2026

- E0 one-shot Tickmill-Demo harness: [PR #10](https://github.com/Flux-web3/TickScalper/pull/10), safety hardening in [PR #14](https://github.com/Flux-web3/TickScalper/pull/14). The owner submitted separate EURUSD/XAUUSD unarmed attachments on 20 Nov. Both log `READY_UNARMED`; the submission contains no order/deal/position lifecycle. A later owner-terminal journal also shows reused E0 Run IDs refused. This is identity/attachment and duplicate-ID protection evidence only; negative-preflight matrix and paired BUY/SELL lifecycle remain open.
- E1/E2 source: [PR #13](https://github.com/Flux-web3/TickScalper/pull/13), hardened through PR #14. PR #15 CI [run 44665949406](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406) passed 75/75 E1/E2 source-policy tests and compiled the E1/E2 no-trade probe with MetaEditor 5.0.0.6327, 0 errors / 0 warnings. The E1/E2 no-trade probe's owner-terminal runtime acceptance remains unverified.
- STR-01 candidate: [PR #15](https://github.com/Flux-web3/TickScalper/pull/15), head `d4176acf218d95c0549cdea80773ac400af3e6e8`. Candidate source-policy passed 9/9 and its synthetic MT5 compile probe compiled 0/0. The owner-terminal journal records the candidate synthetic probe at 30/30 assertions passed; the owner EX5 hash/source commit is not bound. The candidate module itself still creates no TradeIntent and has no broker order/position API.
- The latest build package is [artifact 14597014438](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406/artifacts/14597014438). Its 15 manifest hashes/byte counts were independently checked. This is compile evidence, not broker runtime acceptance.
- STR-01 E3 observer/held-intent bridge is now implemented in [PR #18](https://github.com/Flux-web3/TickScalper/pull/18): it collects DEMO data, evaluates approved research candidates and can map a candidate to a locally held TradeIntent. Broker submission remains hard-disabled. This is not the completed submission-capable integration stage. E0 paired BUY/SELL lifecycle, E1/E2 terminal ledger/restart/concurrency/risk runtime, STR-01 market replay/calibration/net-edge/exit model and a separately reviewed E2-reservation-then-E1-submission build remain incomplete.
- PRs #10, #13, #14 and #15 are open and unmerged. No LIVE execution, strategy profitability, or community distribution is approved.
