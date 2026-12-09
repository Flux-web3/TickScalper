# TickScalper

MT5 tick-scalping research and controlled DEMO execution for EURUSD and XAUUSD.

## Current build

[PR #22](https://github.com/Flux-web3/TickScalper/pull/22) carries the private dual-strategy EA v0.1.6. It remains **open, draft and unmerged**. Use only the exact build artifact whose manifest commit matches the PR head.

- Dedicated Tickmill-Demo account; retail-hedging mode; one MT5 terminal/host.
- One EA instance on the exact EURUSD Market Watch symbol and one on XAUUSD.
- Read the [owner guide](src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md) and [current DEMO protocol](docs/TESTING_PROTOCOL.md) before attaching.

## Strategies and exits

STR-01 is tick-impulse continuation; STR-02 is tick-pullback continuation. New entries are triggered from recovered tick updates, not M1-bar signals. The EA sends no fixed TP. Every entry requires a broker-side initial SL; trailing tightens it, an adverse tick-reversal rule can close before the SL, and a maximum-hold exit remains a failsafe.

**Initial Stop Ticks** is chart-local and editable:
- `0` selects EURUSD **10 trade ticks** or XAUUSD **100 trade ticks**.
- Any positive value overrides the default on that chart.
- These are MT5 trade ticks (`SYMBOL_TRADE_TICK_SIZE`), not pips.

Reversal-exit sensitivity is also chart-local. It requires fresh adverse displacement, velocity and directional persistence, with spread and inter-tick quality gates. It can close a losing position or exit prematurely; the starting thresholds are not performance-validated.

## Chart inputs and shared safeguards

Each chart independently controls its lot, per-trade risk, strategies, tick thresholds, spread/quote limits, initial-stop override, reversal sensitivity, trailing and time-exit settings. Exact requested volume is accepted or denied against broker rules and risk; it is never silently resized.

These account safeguards remain fixed and shared across chart instances: **10% daily-loss threshold, 30% margin ceiling, 8-position cap, and 20% total/per-symbol/per-strategy risk ceilings**. The persistent HALT, reservation ledger and saved equity reference are account-wide. The trading-cost reserve per lot is also shared and must be identical on both charts.

## Execution boundary

Market Execution prefers FOK and uses IOC only if that is the broker-advertised eligible fill mode. Partial or uncertain fills become UNKNOWN/HALTED and require reconciliation; no blind remainder or duplicate retry is sent. A confirmed reversal close also requires a durably identified EA-owned position and a VISIBLE reservation. Its exit latch remains until flat-history reconciliation releases that reservation.

CI compilation and source-policy tests are not evidence of broker-terminal fills or profitability. The v0.1.6 reversal and stop behavior still requires controlled Tickmill-Demo validation. **LIVE use, community execution and profitability claims are not approved.**
