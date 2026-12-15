# TickScalper

MT5 tick-scalping research and controlled DEMO execution for EURUSD and XAUUSD.

## Current build

The private independent-chart EA **v1.1.4** is in [PR #24](https://github.com/Flux-web3/TickScalper/pull/24), branch `feature/tickscalper-independent-chart-risk-2026-12-10`. The PR is **open, draft and unmerged**. Use only a build artifact whose `manifest.json` commit matches the PR head.

- Tickmill-Demo, retail hedging only. Netting, LIVE and Strategy Tester are refused.
- Every chart attachment is independent: its own strategies, 5% daily-loss limit (default), risk policy, magic numbers, ledger and HALT.
- `AUTO` Chart ID = one instance per symbol, stable across restarts.
- Start with the [EA README](src/DUAL_STRATEGY_DEMO_EA_v0.1.0/README.md) and the [owner guide](src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md).

## Strategies and exits

- **STR1** is tick momentum, an impulse continuation.
- **STR2** is an impulse, then a bounded pullback, then a continuation.
- New entries are triggered from recovered tick updates, not bar signals.
- At most one position per strategy per chart.
- Every entry carries a broker-side stop-loss and no take-profit. Exits are by trailing stop, adverse tick reversal, opposite signal, maximum hold time, or the server stop.

## Owner inputs

The Inputs page has 17 plain-language settings in five groups:

1. Basic operation
2. Account protection
3. Trade limits
4. Exits
5. Chart identity and maintenance

Strategy thresholds and engine timings are internal constants. See the EA README for the full list.

## Boundaries

- The daily-loss limit blocks new entries only. Protective exits always continue.
- There is no combined account-wide daily cap.
- Cross-chart coordination (leases, the margin register) uses MT5 `FILE_COMMON` and covers **one Windows host only**.
- Partial or uncertain fills become UNKNOWN and HALT the chart. Nothing is retried blindly.
- Source-policy tests and compilation are not evidence of fills or profitability. **LIVE use and profitability claims are not approved.**
