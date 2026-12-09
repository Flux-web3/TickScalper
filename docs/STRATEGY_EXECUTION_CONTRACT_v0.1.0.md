# Strategy-to-Execution Contract v0.2.0

**Purpose:** define the shared boundary between STR-01/STR-02 and the account-risk/execution engine used by the private DEMO v0.2.0 STR-01 redesign EA.

CI compilation/source tests do not prove broker-terminal order or close lifecycle acceptance.

## 1. Separation of responsibilities

Strategies evaluate market data and emit versioned TradeIntents. They do not call `OrderSend`, `CTrade` or position-close APIs. The E2 governor validates account policy, exposure, risk, margin and reservation capacity. The E1 adapter owns requests, one-shot submission, fill confirmation, closes and history reconciliation.

STR-01 and STR-02 have separate IDs, Magic Numbers, signals, cooldowns, pending-fill confirmation state and owned-position management. They share one account policy, ledger and execution adapter. A retail hedging account is required so both can own a separate position on one symbol.

## 2. TradeIntent and RiskDecision

A TradeIntent binds a unique ID, strategy/version, exact symbol/account, side, Magic Number, exact requested volume, source quote/timestamp, SL/TP, cash-risk budget, spread, quote age and expiry.

The governor returns ALLOW/DENY, reason, exact approved volume, planned stop risk, cost reserve, margin and account exposure. STR-01 computes a broker-grid-aligned volume from its tick-derived stop and cash-risk budget before creating its intent; that exact computed volume is then independently approved or denied by the governor. The governor and adapter never silently resize it. STR-02 retains its exact owner-requested fixed volume and is accepted or denied against broker minimum/maximum/step and the per-trade, total, symbol, strategy and margin budgets.

The saved equity reference anchors percentage-based cash limits. Margin is checked against this saved reference during admission and post-fill verification.

## 3. STR-01 tick-scalping model

STR-01 is a tick-driven short-horizon momentum strategy. It evaluates a rolling window of 12 price changes, requires a maximum lookback horizon of 3 seconds, a maximum adjacent-tick gap of 750 ms, directional persistence of at least 0.70, displacement of at least 6 trade ticks, minimum absolute velocity of 2 ticks/second and a configured maximum spread. These are internal presets, not user Inputs.

Before intent creation, STR-01:
- Builds an initial server-side SL from the RMS of recent tick midpoint changes, current spread and broker minimum stop distance.
- Projects a fraction of observed displacement and checks that projected movement clears current spread and the configured per-lot trading-cost reserve by at least 1.5x.
- Calculates cash loss for 1.00 lot to the proposed stop with `OrderCalcProfit`, adds estimated costs, then rounds the largest allowable lot down to the broker's exact minimum/step grid under the per-trade cash-risk budget, broker maximum and internal 100-lot ceiling.
- Sends `take_profit_price=0`. It does not use a fixed broker TP.

The governor independently measures the intent's stop risk, portfolio exposure, margin and position count. If the broker's minimum lot cannot fit the cash-risk budget, the entry is denied. No volume is enlarged merely to meet an arbitrary lot-size target.

Open STR-01 positions are evaluated on incoming chart-symbol ticks. It requests a market close when estimated net floating profit after the configured cost reserve reaches 0.5R, when opposite tick momentum appears, or when the one-minute maximum holding time is reached. The 500 ms timer remains a fallback management/reconciliation cadence. An exit threshold is a market-exit trigger, not a guaranteed fill or realized profit.

The cost-adjusted edge gate is a heuristic based on recent tick displacement, spread and configured cost reserve. It is not a calibrated expectancy model and does not establish positive profitability. Tickmill-Demo observation, actual fees/slippage, exit lifecycle and outcome analysis remain required.

STR-02 remains a separate closed-M1-bar momentum/session strategy using ATR-based server-side SL/TP and its exact fixed requested lot.

## 4. Account exposure and reservations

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
- actual server-side SL matches the requested level within half a trade tick;
- a positive requested TP matches the broker's TP within half a trade tick; when the intent requests `TP=0`, the broker position must have no TP;
- actual entry price deviation is within the policy;
- actual stop risk, total/symbol/strategy risk, margin and account position count remain within the bound policy.

If any check fails, the reservation stays UNKNOWN and HALT is raised. The EA does not auto-close or normally manage that uncertain position. **If the failure is an SL/TP mismatch, the owner must inspect the actual position immediately and manually close it if either protective level is absent or incorrect.** Never assume protection exists from an order's original request alone.

## 6. Close and reservation release

A close is risk-reducing. The entry spread ceiling is not applied, but a fresh quote, valid permissions and the broker-supported filling mode remain required. The EA closes only a durably owned position and sends the close once. STR-01 evaluates profit/reversal/time exits on incoming ticks; the 500 ms timer remains the fallback.

A reservation releases only after the position is flat, no matching order remains and position-ID history proves opposite-direction exits with equal total entry/exit volume. SL, TP, stop-out, EA and fully reconciled manual terminal/mobile/web exits are accepted. Reversals, close-by, mismatched IDs/symbol/direction, missing history or partial volume remain unresolved.

## 7. Orphaned submission recovery

If the terminal restarts or the EA is removed after SUBMITTED but before a position ID is recorded, the active reservation remains. When detected by the manager, it raises the persistent shared account HALT, blocking both strategies across both charts. The one-time **Reconcile Unconfirmed Submissions** owner input runs after a grace period (60 seconds default) and requires master/global Algo Trading OFF plus explicit broker-history review.

The governor checks live positions/orders and broker deal/order history. It binds an identified position ID and keeps the reservation active if exposure/deal evidence exists. It releases only after flat-history verification, or where no live position/order/deal exists after the grace and the owner confirms review, or a rejected/cancelled/expired order has unchanged remaining volume. Ambiguous/partial/unavailable history stays reserved. This is not a force-clear and does not clear the persistent HALT. Once all orphan reservations are reconciled/released and the account is flat, the owner must clear HALT separately.

## 8. Daily stop and emergency HALT

Daily P&L uses the broker-server day, trading deal profit/costs and current floating losses across the account. Floating gains do not offset realised losses; overnight floating losses can trigger an early daily stop. The stop blocks new entries for the rest of that broker day, is rechecked immediately before OrderSend and recalculated after rollover. It does not close positions or create persistent HALT.

Persistent HALT is reserved for serious execution/reconciliation errors, including ambiguous IOC partial fills. It does not auto-liquidate. The clear control requires the cause resolved, account flat, no orders, all reservations RELEASED, EA Inputs master **Allow DEMO Trading** OFF and MT5 main-toolbar global **Algo Trading** OFF. The separate EA Properties **Allow Algo Trading** permission is a different switch and does not replace those two requirements.

## 9. Runtime and technical constraints

- STR-01 tick-path position management uses an in-memory reservation snapshot between durable refreshes; the append-only ledger is not replayed for each incoming market quote. Durable reservation refresh and reconciliation still occur on the timer and when the position identity changes.
- Position/strategy timer remains 500 ms. STR-01 exits run on incoming ticks, with the timer as a fallback. Lower timer intervals increase terminal CPU use; server-side SL remains the protective fallback.
- Ledger has no fixed intent-count cutoff; dynamic allocation/file errors fail closed. Full append-only history replay can grow in memory/processing cost; safe archival/compaction is not implemented.
- Exclusive FILE_COMMON locking coordinates processes on one host only.
- Pending-order risk sizing, correlation/FX-factor concentration, peak-to-trough drawdown, automated IOC partial-fill completion/remainder sizing, RETURN filling and automated HALT liquidation are not implemented. IOC partial results are handled fail-closed as UNKNOWN plus shared HALT and require operator reconciliation.
- No broker-terminal fills, slippage, profitability or LIVE behavior is proven by CI.

The v0.2.0 STR-01 redesign is a separate draft PR stacked on the private DEMO execution branch. Current scope is private owner testing on a dedicated Tickmill-Demo hedging account. LIVE execution, community distribution and profitability claims are not approved.


## Entry quote freshness and event scheduling

New order submissions are attempted only from the chart-symbol `OnTick` event. The millisecond timer remains responsible for STR-02 closed-M1-bar signal refresh, pending fill confirmation, shared policy refresh and fallback position management; it must not submit entries using a cached quote. STR-01 also manages existing positions on incoming ticks before it considers another entry. `TryOpenStrategyTrade` fetches the current symbol quote and preserves the configured maximum quote age. The log distinguishes quote retrieval failure, invalid bid/ask/timestamp, negative age/clock skew, and a quote older than the allowed age. The age guard is not relaxed to increase trade frequency.
