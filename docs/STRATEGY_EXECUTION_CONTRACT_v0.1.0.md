# Strategy-to-Execution Contract v0.1.1

**Purpose:** define the shared boundary between STR-01/STR-02 and the account-risk/execution engine used by the PR #19 private DEMO EA.

CI compilation/source tests do not prove broker-terminal order or close lifecycle acceptance.

## 1. Separation of responsibilities

Strategies evaluate market data and emit versioned TradeIntents. They do not call `OrderSend`, `CTrade` or position-close APIs. The E2 governor validates account policy, exposure, risk, margin and reservation capacity. The E1 adapter owns requests, one-shot submission, fill confirmation, closes and history reconciliation.

STR-01 and STR-02 have separate IDs, Magic Numbers, signals, cooldowns, pending-fill confirmation state and owned-position management. They share one account policy, ledger and execution adapter. A retail hedging account is required so both can own a separate position on one symbol.

## 2. TradeIntent and RiskDecision

A TradeIntent binds a unique ID, strategy/version, exact symbol/account, side, Magic Number, exact requested volume, source quote/timestamp, SL/TP, cash-risk budget, spread, quote age and expiry.

The governor returns ALLOW/DENY, reason, exact approved volume, planned stop risk, cost reserve, margin and account exposure. **Volume is not rounded down:** the exact owner-requested lot is accepted or denied against broker minimum/maximum/step and the per-trade, total, symbol, strategy and margin budgets.

The saved equity reference anchors percentage-based cash limits. Margin is checked against this saved reference during admission and post-fill verification.

## 3. Account exposure and reservations

- All visible positions contribute to total/per-symbol risk, used margin and account position count, including manual and other-EA positions.
- Active reservations not represented by visible positions also contribute; matching position+reservation is counted once.
- Strategy-specific risk is attributed through the EA reservation ledger.
- Any pending account order blocks new entries because pending-order sizing/remainder risk is not implemented.
- Existing positions need a measurable server-side SL and fresh quote; otherwise new entries are blocked.
- Only one active reservation is allowed per strategy/symbol. STR-01 and STR-02 can each own a position on the same symbol under hedging.

## 4. Broker execution modes

Request/Instant entries use FOK, enforce configured deviation before OrderSend and verify actual fill deviation after position visibility.

Market entries use broker-supported FOK when available; otherwise they use IOC only when the symbol advertises `SYMBOL_FILLING_IOC`. FOK is preferred when both are available. The broker chooses the fill price, so a Market request carries no price/deviation cap. The adapter checks quote age, spread and source-intent drift before submission, then validates actual fill deviation and risk after the position appears.

Market with neither FOK nor IOC, Exchange and unknown modes are rejected. Each chart prints `BROKER SYMBOL PREFLIGHT`; both must report `entry_compatible=YES` and show the selected fill mode.

IOC can fill less than requested. A `TRADE_RETCODE_DONE_PARTIAL` entry is **not** accepted as a successful full order: the reservation becomes UNKNOWN, a persistent shared account HALT is latched, and no automatic remainder request or retry is made. The owner must inspect the actual remaining position, broker history and server-side SL/TP. A full `TRADE_RETCODE_DONE` continues through normal position identity, exact-volume, SL/TP, deviation and risk validation.

Market close requests also omit price/deviation, which MQL5 does not use for Market Execution. Request/Instant close requests carry the current opposite-side quote and deviation. Market closes use the same FOK-preferred/IOC-fallback mode. A partial IOC close retains its reservation as UNKNOWN, latches shared HALT and requires operator reconciliation; it is never automatically retried.

## 5. Fill confirmation and post-fill protection

Post-fill confirmation is non-blocking: each strategy stores a pending intent/decision and checks it on incoming ticks and the owner-configurable management timer. The default confirmation timeout is 3 seconds; timeout or an integrity error marks UNKNOWN and latches a persistent HALT. No uncertain order is blindly retried.

The governor verifies:
- correct symbol, Magic Number, side and stable position ID;
- actual volume equals the approved volume;
- actual server-side SL and TP both match the requested protective prices within half a trade tick;
- actual entry price deviation is within the policy;
- actual stop risk, total/symbol/strategy risk, margin and account position count remain within the bound policy.

If any check fails, the reservation stays UNKNOWN and HALT is raised. The EA does not auto-close or normally manage that uncertain position. **If the failure is an SL/TP mismatch, the owner must inspect the actual position immediately and manually close it if either protective level is absent or incorrect.** Never assume protection exists from an order's original request alone.

## 6. Close and reservation release

A close is risk-reducing. The entry spread ceiling is not applied, but a fresh quote, valid permissions and FOK remain required. The EA closes only a durably owned position and sends the close once.

A reservation releases only after the position is flat, no matching order remains and position-ID history proves opposite-direction exits with equal total entry/exit volume. SL, TP, stop-out, EA and fully reconciled manual terminal/mobile/web exits are accepted. Reversals, close-by, mismatched IDs/symbol/direction, missing history or partial volume remain unresolved.

## 7. Orphaned submission recovery

If the terminal restarts or the EA is removed after SUBMITTED but before a position ID is recorded, the active reservation remains. When detected by the manager, it raises the persistent shared account HALT, blocking both strategies across both charts. The one-time **Reconcile Unconfirmed Submissions** owner input runs after a grace period (60 seconds default) and requires master/global Algo Trading OFF plus explicit broker-history review.

The governor checks live positions/orders and broker deal/order history. It binds an identified position ID and keeps the reservation active if exposure/deal evidence exists. It releases only after flat-history verification, or where no live position/order/deal exists after the grace and the owner confirms review, or a rejected/cancelled/expired order has unchanged remaining volume. Ambiguous/partial/unavailable history stays reserved. This is not a force-clear and does not clear the persistent HALT. Once all orphan reservations are reconciled/released and the account is flat, the owner must clear HALT separately.

## 8. Daily stop and emergency HALT

Daily P&L uses the broker-server day, trading deal profit/costs and current floating losses across the account. Floating gains do not offset realised losses; overnight floating losses can trigger an early daily stop. The stop blocks new entries for the rest of that broker day, is rechecked immediately before OrderSend and recalculated after rollover. It does not close positions or create persistent HALT.

Persistent HALT is reserved for serious execution/reconciliation errors, including ambiguous IOC partial fills. It does not auto-liquidate. The clear control requires the cause resolved, account flat, no orders, all reservations RELEASED, EA Inputs master **Allow DEMO Trading** OFF and MT5 main-toolbar global **Algo Trading** OFF. The separate EA Properties **Allow Algo Trading** permission is a different switch and does not replace those two requirements.

## 9. Runtime and technical constraints

- Position/strategy timer is editable: 500 ms default, 100 ms minimum. Lower values increase terminal CPU use; server-side SL/TP remains the protective fallback.
- Ledger has no fixed intent-count cutoff; dynamic allocation/file errors fail closed. Full append-only history replay can grow in memory/processing cost; safe archival/compaction is not implemented.
- Exclusive FILE_COMMON locking coordinates processes on one host only.
- Pending-order risk sizing, correlation/FX-factor concentration, peak-to-trough drawdown, automated IOC partial-fill completion/remainder sizing, RETURN filling and automated HALT liquidation are not implemented. IOC partial results are handled fail-closed as UNKNOWN plus shared HALT and require operator reconciliation.
- No broker-terminal fills, slippage, profitability or LIVE behavior is proven by CI.

PR #19 remains open, draft and unmerged. Current scope is private owner testing on a dedicated Tickmill-Demo hedging account. LIVE execution, community distribution and profitability claims are not approved.


## Entry quote freshness and event scheduling

New order submissions are attempted only from the chart-symbol `OnTick` event. The millisecond timer remains responsible for STR-02 closed-M1-bar signal refresh, pending fill confirmation, shared policy refresh and open-position management; it must not submit entries using a cached quote. `TryOpenStrategyTrade` fetches the current symbol quote and preserves the configured maximum quote age. The log distinguishes quote retrieval failure, invalid bid/ask/timestamp, negative age/clock skew, and a quote older than the allowed age. The age guard is not relaxed to increase trade frequency.
