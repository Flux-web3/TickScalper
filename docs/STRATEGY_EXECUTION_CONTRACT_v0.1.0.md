# Strategy-to-Execution Contract v0.1.1

**Purpose:** define the shared boundary between STR-01/STR-02 signal generation and the account-risk/execution engine used by the PR #19 private DEMO EA.

This is both an interface reference and a statement of the current v0.1.1 implementation. Native compilation/source tests do not prove broker-terminal order or close lifecycle acceptance.

## 1. Architectural rule

A strategy evaluates market data and emits a versioned TradeIntent. Strategy modules do not call `OrderSend`, `CTrade`, `PositionClose` or broker-specific execution APIs. The shared E2 governor validates account policy, market/exposure state, risk, margin and reservation capacity. The E1 adapter owns request checks, one-shot submission, fill confirmation, position close and history reconciliation.

STR-01 and STR-02 use separate strategy IDs, Magic Numbers, signals, cooldowns and position-management logic. Both share the same account policy, ledger and execution adapter. The account must be hedging so the two strategies can own separate positions on the same symbol.

## 2. TradeIntent

The current MQL5 contract binds:
- unique intent ID and strategy ID/version;
- exact broker symbol and account profile;
- side, Magic Number and exact requested volume;
- reference Bid/Ask and source quote timestamp;
- initial stop-loss and take-profit;
- maximum cash risk, spread, quote age and expiry.

An intent is rejected if incomplete, expired, duplicate, inconsistent with the saved account policy, or outside broker contract rules.

## 3. RiskDecision

The governor returns ALLOW/DENY, reason code, exact approved volume, planned stop risk, cost reserve, required margin and pre-trade account/symbol exposure.

**Volume is not rounded down.** The requested lot is either accepted exactly or denied. The EA checks the broker minimum, maximum and volume step, calculates the stop outcome in account currency, adds the configured per-lot cost reserve, and verifies the per-trade, total, per-symbol, per-strategy and margin budgets. It does not silently resize an order.

The saved equity reference anchors per-trade, daily-loss, total-risk, per-symbol-risk, per-strategy-risk and margin-use percentages. The margin ceiling is checked against saved reference equity in both admission and post-fill validation. Broker-required free margin and OrderCheck remain separate constraints.

## 4. Account exposure and reservation

The governor is account-wide:
- all visible positions contribute total/per-symbol risk, margin and the maximum position count;
- external/manual positions and other-EA positions are included;
- any pending order on the account blocks new entries because pending-order risk/remainder handling is not implemented;
- active reservations not yet represented by visible positions contribute risk, margin and the maximum position count;
- a matched reservation and its live position are counted once;
- per-strategy risk is attributed from the EA ledger.

Only one active reservation is allowed per strategy/symbol. STR-01 and STR-02 can own separate positions on the same symbol on a hedging account, but the same strategy cannot stack another active position on that symbol.

## 5. OrderRequest and execution

The execution adapter creates a market order request with the exact approved lot, Magic Number and broker-side initial SL/TP. It rechecks quote freshness, spread, deviation, stop distance and symbol contract values before submission. `OrderCheck` must pass; the adapter persists SUBMITTED and invokes `OrderSend` once. API acceptance is not a confirmed fill.

The current entry adapter requires price-bounded Request/Instant execution with FOK. Market/Exchange entry execution is deliberately unsupported because the configured maximum price deviation cannot be guaranteed before fill. The actual per-symbol execution/filling modes are logged during EA attachment.

A fill is accepted only after the adapter confirms exact symbol, Magic Number, side, requested volume, stable position identifier, attached SL/TP and actual fill deviation/risk. Unknown, partial or contradictory outcomes retain the reservation and require manual reconciliation; the EA never blindly retries.

## 6. Close and reservation release

A close is a separate risk-reducing operation for the durably owned position. The entry spread ceiling is not applied to closes. A close still requires a fresh valid quote, permissions and broker-supported FOK; uncertain or partial outcomes remain CLOSING/UNKNOWN and are not blindly retried.

A reservation is RELEASED only after the position is flat, no matching order remains, and position-ID history confirms opposite-direction exits with matching total entry/exit volume. Valid exits include broker SL, TP, stop-out, EA close with matching Magic Number, and manual terminal/mobile/web close. Reversals, close-by, mismatched direction/symbol/position IDs, missing history and volume mismatches remain unresolved.

## 7. Daily loss and emergency circuit breaker

Daily P&L uses the broker-server calendar day, closed-deal profit/commission/swap/fees and current floating losses. External cash deposits/credits are excluded; floating gains do not offset realised losses in this conservative daily check. Reaching the configured threshold denies new entries for the remainder of that broker day. It is checked at reservation/admission and again immediately before OrderSend, then recalculated on the next broker day. If the threshold is crossed only after an order has been accepted, the protected position is reconciled and managed normally; later entries remain blocked. A failed pre-send validation releases the unused reservation only after confirming no matching position/order exists. A daily threshold does not close positions or create a permanent emergency HALT.

A persistent emergency HALT is separate and is reserved for serious execution/reconciliation failures. It does not auto-liquidate positions. The one-time **Clear Persistent Emergency Halt** input can clear it only after the cause is resolved, the account is flat, no pending orders remain, all reservations are RELEASED, and master trading is OFF.

## 8. Known implementation boundaries

- Tickmill-Demo only, hedging only, EURUSD/XAUUSD symbol families only; Strategy Tester and LIVE are rejected.
- Market/Exchange entry execution is not yet supported.
- Pending account orders and unprotected/unmeasurable external positions block new entries.
- The ledger is append-only and has a 50,000 unique-intent technical capacity; it fails closed at capacity. Safe archive/rotation is required before sustained high-volume production.
- The exclusive FILE_COMMON lock coordinates processes on one host, not separate computers/VPS hosts.
- Correlation/FX-factor concentration, peak-to-trough equity drawdown, full pending-order risk modelling, IOC/RETURN partial-fill management and automated HALT liquidation are not implemented in this build.
- No broker-terminal fill, live slippage, strategy profitability or LIVE behaviour is proven by CI.

## 9. Current stage — 8 December 2026

PR #19 integrates STR-01 and STR-02 into the private owner DEMO EA. The current controlled test sequence is STR-01 alone, STR-02 alone, then both together on EURUSD and XAUUSD. The working PR remains open, draft and unmerged. Use the [current testing protocol](TESTING_PROTOCOL.md), [E1/E2 as-built reference](EXECUTION_CORE_E1_E2_SPEC_v0.1.0.md) and [owner guide](../src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md).

**Owner-terminal fills, position lifecycle, exit reconciliation, restart recovery and real Tickmill symbol execution-mode compatibility remain to be verified.** No LIVE use, community distribution or profitability claim is approved.
