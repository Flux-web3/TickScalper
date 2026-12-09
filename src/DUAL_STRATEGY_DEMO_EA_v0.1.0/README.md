# TickScalper Tick-Driven Dual DEMO EA v0.1.6

Private MT5 owner-test build for a Tickmill-Demo retail-hedging account. This revision replaces the prior M1/session-momentum entry logic with two tick-scalping strategies. It is not approved for LIVE use and has no demonstrated profitability.

## Strategy model

- **STR-01 — Tick impulse continuation.** Evaluates recent Bid/Ask updates for directional displacement, persistence, velocity, spread and inter-tick timing.
- **STR-02 — Tick pullback continuation.** Detects a short tick impulse, waits for a bounded pullback, then looks for a continuation move before the setup expires.

Both strategies are evaluated on each newly recovered Bid/Ask tick, in timestamp order. MT5 can coalesce `OnTick` notifications while an EA is busy, so the EA uses `CopyTicksRange(COPY_TICKS_ALL)` and a millisecond/within-millisecond cursor to recover the available terminal tick sequence. If history synchronization, ordering, cursor reconciliation or batch processing is uncertain, new entries fail closed. It does not infer missing ticks.

This is **retail MT5 tick scalping**, not exchange-colocated institutional HFT. A Tickmill retail/CFD account does not expose exchange matching-engine access, direct market-by-order data or colocated execution. Entry latency and fill quality remain broker-, terminal-, VPS- and market-dependent.

## Exits: no fixed take-profit

The EA sends **no fixed TP**. Each accepted entry must have a broker-side initial SL. The editable `Initial Stop Ticks` input is chart-local: `0` selects automatic starting defaults (EURUSD: **10 trade ticks**; XAUUSD: **100 trade ticks**), while any positive value overrides that chart's default. These are MT5 trade ticks (`SYMBOL_TRADE_TICK_SIZE`), not pips. Once unrealised movement reaches the chart's trailing activation threshold, the EA requests a server-side SL improvement at the configured trailing distance and step.

A separate **tick-reversal exit** evaluates recent quote displacement, adverse velocity, directional persistence, spread and inter-tick quality. When the configured adverse move is confirmed, the EA latches the exit and attempts a close after validating the matching durable position reservation. New entries pause until the close is reconciled. It can exit before the initial SL, including at a loss; it can also produce false exits and must be calibrated on DEMO.

Trailing updates are monotonic: a BUY stop can only move higher; a SELL stop can only move lower. The EA preserves any existing TP rather than adding one, checks broker stop/freeze distances, verifies the modified position values after a successful response and continues risk-reducing trailing for an identified UNKNOWN fill when trade permissions and a fresh quote are available.

A separate maximum-hold time exit is a failsafe. If the market never reaches trailing activation, the initial broker-side SL remains the primary protection. Stop execution can still be affected by gaps, slippage, liquidity and broker rules; a trailing stop does not guarantee a particular exit price.

## Per-chart settings versus account-wide safeguards

Each chart instance owns its own:
- New-entry switch and STR-01 / STR-02 switches.
- Requested lot size and per-trade risk percentage.
- Spread ceiling, quote-age guard and entry-deviation tolerance.
- Tick lookbacks, impulse/pullback thresholds, velocity gates and cooldowns.
- Initial stop override, reversal-exit sensitivity, trailing activation/distance/step and maximum holding time.
- Broker-cost review status.

EURUSD and XAUUSD can therefore use different settings. Lot size, per-trade risk, execution settings and strategy thresholds are **not bound to the other chart's configuration**.

The account ledger, emergency HALT, daily-loss limit, equity reference, total/per-symbol/per-strategy exposure ceilings, position cap and margin ceiling remain account-wide. The per-lot cost reserve is also part of the shared account policy and must be kept identical across charts. The shared FILE_COMMON lock coordinates instances in the same MT5 terminal installation/host; it does not coordinate separate VPSs or separate computers.

## Execution and safety

- Every strategy/symbol has an independent Magic Number, intent ID, cooldown and pending-fill confirmation.
- Requested volume is validated against the live broker minimum, maximum and volume step. It is never silently resized.
- Planned risk to the initial SL is calculated for the exact requested volume before reservation.
- The E1/E2 governor counts visible positions and durable reservations across the account.
- Market Execution may use broker-supported IOC when FOK is unavailable. Partial or ambiguous execution remains UNKNOWN/HALTED and is never auto-retried.
- An identified fill with verified server-side protection but adverse slippage beyond the configured tolerance is kept visible/manageable; a persistent account entry HALT blocks new exposure while trailing/time exits can continue. Actual stop-risk, SL/TP identity and combined account-risk checks remain hard fail-closed conditions.
- Missing/wrong server SL, volume/identity mismatch, unmeasurable risk or uncertain order history still requires manual reconciliation.
- The account HALT blocks new entries on every chart. It is only cleared after the account is flat, active orders are absent and all reservations are RELEASED.

See [OWNER_TEST_GUIDE.md](OWNER_TEST_GUIDE.md) for chart setup, account-policy migration and the demo acceptance sequence.

**Release boundary:** private DEMO testing only. Native MetaEditor compilation, source-policy tests, broker-side stop verification and observed demo execution evidence are required before owner acceptance. No profitability or LIVE-readiness claim is made.
