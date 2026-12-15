# Strategy-to-Execution Contract v0.1.2

**Purpose:** define the STR-01/STR-02 boundary and the shared risk/execution lifecycle used by the private dual-strategy DEMO EA in PR #22 (v0.1.6).

CI tests and compilation do not prove broker-terminal fills, exits or profitability.

## 1. Responsibilities

Strategies consume recovered tick features and emit versioned TradeIntents. They do not call `OrderSend`, `CTrade` or position-close APIs. The E2 governor validates policy, volume, stop risk, margin and exposure. The E1 adapter owns order requests, one-shot submission, fill confirmation, closes and history reconciliation.

STR-01 and STR-02 have independent IDs, Magic Numbers, signals, cooldowns, pending-fill state and position management. They share the account policy, reservation ledger and execution adapter. A retail-hedging account is required for separate strategy positions on one symbol.

## 2. TradeIntent and risk

A TradeIntent binds unique intent ID, strategy/version, account/symbol, side, Magic Number, exact requested volume, source quote/timestamp, SL/TP, per-trade cash-risk budget, spread, quote age and expiry.

In fixed-lot mode (the default for other EAs), the governor accepts the exact requested volume or denies it against broker min/max/step and risk/margin limits; it never silently resizes volume. In risk-sizing mode (`size_volume_to_risk`, used by the dual-strategy EA since decision D8), the requested volume is a cap and the governor sizes the lot inside the same locked admission step. The lot is floored to the broker step, is never rounded up, and must still pass the unchanged risk and margin checks. Planned loss is calculated from the actual broker-side initial SL and exact lot.

Initial Stop Ticks is chart-local. Input `0` resolves to 10 trade ticks for EURUSD and 100 trade ticks for XAUUSD; any positive input overrides that chart. All trade-tick distances use `SYMBOL_TRADE_TICK_SIZE`, not pips. New intents request server SL and TP=0.

The governor returns ALLOW/DENY with reason, approved volume, planned stop risk, cost reserve, margin and account exposure.

## 3. Account exposure and reservations

- All visible positions contribute to account total/per-symbol risk, used margin and position count, including manual and other-EA positions.
- Active reservations not represented by visible positions also contribute; a matched position and reservation count once.
- Strategy risk is attributed through the durable ledger.
- Any pending account order blocks new entries because pending-order remainder risk is not implemented.
- Existing positions need measurable server-side SL and fresh quotes; otherwise new entries are blocked.
- One active reservation is allowed per strategy/symbol. STR-01 and STR-02 can each own one position on the same symbol under hedging.

Account-wide safeguards are fixed in this EA source: 10% daily loss, 30% maximum margin use, 8 account positions, and 20% total/per-symbol/per-strategy open-risk ceilings. The lot, per-trade risk, deviation, strategy inputs, stop and reversal sensitivity are chart-local. The per-lot cost reserve is shared and must match across chart instances.

## 4. Broker execution modes

Request/Instant entries use FOK and enforce configured deviation before submission and after fill.

Market entries prefer broker-supported FOK; otherwise IOC is used only when `SYMBOL_FILLING_IOC` is advertised. The broker controls Market fill price, so there is no guaranteed pre-fill deviation cap. The adapter checks quote age, spread, source-intent drift and volume before submission, then validates actual fill deviation and risk after position visibility.

Market with neither FOK nor IOC, Exchange and unknown modes are rejected. Both charts must report `BROKER SYMBOL PREFLIGHT: entry_compatible=YES`.

IOC partial entries become UNKNOWN, latch persistent shared HALT and require operator review. No automatic remainder order or duplicate retry is sent. Partial IOC closes also retain the reservation and require reconciliation.

## 5. Fill confirmation and protection

Fill confirmation is non-blocking. Each strategy has a separate pending intent and polls on incoming ticks and the editable management timer (100 ms default). The default confirmation timeout is 3 seconds. An uncertain timeout/integrity result becomes UNKNOWN/HALT; no blind retry is made.

The governor verifies symbol, Magic Number, side, stable position ID, exact volume, server SL/TP, actual fill deviation, stop risk, account exposure and margin. New positions must have the requested server-side SL and TP=0. A missing or incorrect SL/TP is UNKNOWN/HALTED: inspect the broker position immediately and manually intervene if protection is absent or incorrect.

## 6. Position exits and reservation release

The E1 adapter is the only component that submits broker closes. The position manager can request a close for:
- maximum-hold failsafe;
- an opposite strategy signal; or
- a confirmed adverse tick reversal.

The reversal detector evaluates a fresh feature window against the held position direction. It requires minimum adverse displacement, adverse velocity and directional persistence, while rejecting stale, wide-spread or poor inter-tick data. It only targets the matching STR-01/STR-02 Magic Number. Before close, the manager requires an exact owned position and a durable `VISIBLE` reservation, then uses the adapter's one-shot close path. The reversal latch pauses new entries until flat-history reconciliation releases the reservation. Partial/uncertain close outcomes are not duplicated; they remain CLOSING/UNKNOWN for manual reconciliation.

A reservation releases only when the position is flat, no matching order remains and position-ID history proves opposite-direction exits with equal aggregate entry/exit volume. SL, time, reversal and EA close outcomes can be accepted when fully reconciled. Partial volume, close-by, position reversal/netting, mismatched IDs/symbol/direction or incomplete history remains unresolved.

A server-side initial SL is the protective fallback. A reversal rule can close a losing trade early or exit prematurely; thresholds are uncalibrated and do not imply profitability.

## 7. Orphaned submission recovery and HALT

If terminal restart/EA removal occurs after SUBMITTED but before a position ID is recorded, the durable reservation remains. Detection latches shared HALT, blocking both strategies on both charts. The one-time Reconcile Unconfirmed Submissions action uses a grace period (60 seconds default), live positions/orders and broker deal/order history. It requires global Algo Trading and chart entry switches OFF plus owner history review.

Found exposure remains reserved until flat-history verification. No-fill reservation release is allowed only with the configured grace and required history evidence. This action does not clear HALT. HALT clearing is separate and requires account flat, no pending orders and every reservation RELEASED.

## 8. Runtime and release constraints

- New entries are tick-event driven. The timer manages pending fills, shared policy refresh, trailing/reversal exits and position reconciliation; it does not submit entries or wait for an M1 close.
- Position-management timer default is 100 ms (100 ms minimum). Lower timer settings are not supported. Server-side SL remains the protective fallback if the EA/terminal is interrupted.
- FILE_COMMON locking coordinates MT5 processes on one host, not separate VPS hosts.
- Pending-order sizing/remainder management, correlation/FX concentration, peak-to-trough drawdown, IOC auto-completion, RETURN filling and automated HALT liquidation are not implemented.
- CI does not prove Tickmill fills, reversal behavior, actual slippage, profitability or LIVE safety.

PR #22 is open, draft and unmerged. Scope is controlled private Tickmill-Demo owner testing only. LIVE execution, community distribution and profitability claims are not approved.
