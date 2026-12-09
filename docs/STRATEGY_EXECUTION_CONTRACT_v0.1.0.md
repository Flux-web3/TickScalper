# Strategy-to-Execution Contract v0.1.1

**Purpose:** define the shared boundary between STR-01/STR-02 and the account-risk/execution engine used by the PR #19 private DEMO EA.

Native compilation/source tests do not prove broker-terminal order or close lifecycle acceptance.

## 1. Separation of responsibilities

A strategy evaluates market data and emits a versioned TradeIntent. Strategy modules do not call OrderSend, CTrade or position-close APIs. The E2 governor validates account policy, market/exposure state, risk, margin and reservation capacity. The E1 adapter owns request checks, one-shot submission, fill confirmation, close and history reconciliation.

STR-01 and STR-02 have separate IDs, Magic Numbers, signals, cooldowns and position management. They share one account policy, ledger and execution adapter. A retail hedging account is required so both strategies can own separate positions on the same symbol.

## 2. TradeIntent and RiskDecision

A TradeIntent binds a unique ID, strategy/version, exact symbol/account, side, Magic Number, exact requested volume, source quote and timestamp, SL/TP, cash-risk budget, spread, quote age and expiry.

The governor returns ALLOW/DENY, reason, exact approved volume, planned stop risk, cost reserve, margin and account exposure. **Volume is not rounded down:** the exact user-requested lot is accepted or denied against broker minimum/maximum/step and the per-trade, total, symbol, strategy and margin budgets.

The saved equity reference anchors percentage-based cash limits. The margin ceiling is checked against that saved reference during admission and post-fill verification.

## 3. Account exposure and reservations

- All visible positions contribute to total/per-symbol risk, used margin and account position count, including manual and other-EA positions.
- Active reservations not yet represented by a visible position also contribute; a matching position and reservation are counted once.
- Strategy-specific risk is attributed through the EA reservation ledger.
- Any pending account order blocks new entries because pending-order risk/remainder handling is not implemented.
- Existing positions need a measurable server-side stop and a fresh quote; otherwise new entries are blocked.
- Only one active reservation is allowed per strategy/symbol. STR-01 and STR-02 can each own a position on the same symbol under hedging.

## 4. Order execution modes

Request/Instant entries require FOK and enforce the configured deviation before OrderSend, then verify actual fill deviation after position visibility.

Market entries are supported only when SYMBOL_FILLING_FOK is present. The broker chooses the fill price, so the request carries no price/deviation cap. The adapter still checks quote age, spread and source-intent drift before submission, then validates the actual fill deviation and stop risk after the position appears.

Market-without-FOK, Exchange and unknown modes are rejected. Each chart prints BROKER SYMBOL PREFLIGHT; both must report entry_compatible=YES.

A post-fill identity, volume, stop, deviation, risk, margin or exposure mismatch retains UNKNOWN and a persistent HALT. The EA does not auto-close this uncertain Market position; broker-side SL/TP remains attached and the owner must manually reconcile/close it. Position visibility is checked for the editable timeout (3 seconds default); expiry also creates UNKNOWN/HALT. No uncertain order is retried blindly.

## 5. Close and reservation release

A close is risk-reducing. The entry spread ceiling is not applied, but a fresh quote, valid permissions and FOK are still required. The EA closes only the durably owned position and sends a close once.

A reservation is released only after the position is flat, no matching order remains and position-ID history proves opposite-direction exits with equal entry/exit volume. SL, TP, stop-out, EA and fully reconciled manual terminal/mobile/web exits are accepted. Reversals, close-by, mismatched position IDs/symbol/direction, missing history or partial volume remain unresolved.

## 6. Daily stop and emergency HALT

Daily P&L uses the broker-server day, trading deal profit/costs and current floating losses across the account. Floating gains do not offset realised losses; an overnight floating loss can trigger the stop early. The daily stop blocks new entries for the remainder of that broker day, is rechecked before OrderSend and recalculated after rollover. It does not close positions or create a persistent HALT.

A persistent HALT is separate and is used for serious execution/reconciliation failures. It does not auto-liquidate. The one-time clear control requires the cause resolved, account flat, no orders, all reservations RELEASED and master trading OFF.

## 7. Technical constraints and release boundary

- 50,000 unique-intent ledger capacity; append-only and fail-closed. Archive/compaction must be tested before sustained high-volume production.
- Exclusive FILE_COMMON locking coordinates processes on one host only.
- Pending-order exposure and correlation/FX-factor portfolio concentration are not modelled.
- Position management runs on a one-second timer; server-side SL/TP is the protective fallback.
- No broker-terminal fill, slippage, profitability or LIVE behaviour is proven by CI.

PR #19 remains open, draft and unmerged. Current scope is private owner testing on a dedicated Tickmill-Demo hedging account. LIVE execution, community distribution and profitability claims are not approved.
