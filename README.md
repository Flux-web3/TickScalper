# TickScalper

MetaTrader 5 / MQL5 project researching and validating tick-based trading strategies for EURUSD and XAUUSD.

## Current test stage

The current private owner-test EA is **PR #19 — Dual Strategy DEMO EA**. It runs STR-01 and STR-02 independently through shared E1/E2 risk and execution code.

- [PR #19](https://github.com/Flux-web3/TickScalper/pull/19) is open, draft and unmerged.
- The active test stage is controlled algorithmic trading on a dedicated Tickmill-Demo hedging account.
- The previous no-trade startup check is skipped as a separate acceptance gate.
- Use the [owner trading test guide](src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md) and [testing protocol](docs/TESTING_PROTOCOL.md).

## Daily-loss limit

InpDailyLossLimitPercent is an editable EA input, defaulting to **10.00%** (greater than 0 and up to 10.00%). The percentage is converted to a fixed account-currency threshold using equity when the shared risk policy is bound. Changing a saved value requires an explicit policy rebind while flat, with no open positions, pending orders or active reservations. Both chart instances must have identical shared risk/cost inputs.

## Build and safety

The 10% default changed the MQL5 source, so do not use previous EX5 artifacts, especially artifact 16089670739 (2% default). Install only the latest successful native build generated from the updated PR #19 head; verify the manifest, source commit and EX5 SHA-256.

- Tickmill-Demo only; LIVE accounts rejected.
- Hedging account only; Strategy Tester rejected.
- Max 0.01 lots per entry, 4% max margin use and four open positions.
- Broker-side SL/TP, account-wide shared risk and independent strategy ownership remain required.

## Test sequence

1. STR-01 alone on both symbols.
2. STR-02 alone on both symbols.
3. Both strategies together.

Run daily-loss accounting, execution, position ownership, protective-stop, recovery and strategy-data checks alongside the actual DEMO order tests. Pause new entries immediately on any critical risk or reconciliation defect. Do not deliberately lose 10% to test the daily-loss stop.

No LIVE execution, community distribution, 48-hour pilot or profitability claim is approved. Keep PR #18 observer and E0 harness artifacts separate from PR #19.