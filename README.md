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

The 10% default and subsequent restart-safety fixes are included in the latest native build. Do not use earlier EX5 artifacts, especially artifact 16089670739 (2% default). Use [CI run 48069014824](https://github.com/Flux-web3/TickScalper/actions/runs/48069014824) and [artifact 16171830994](https://github.com/Flux-web3/TickScalper/actions/runs/48069014824/artifacts/16171830994). Source commit: `982ad369b8d4c73e19dfa7ffb1736d3c754610ea`; dual EA SHA-256: `6A2503017EFF2ACBCE7249C7960C1ED68C1B4D79D1F5D21F2E058174B95695B1`. - [Latest CI run 48069014824](https://github.com/Flux-web3/TickScalper/actions/runs/48069014824), [artifact 16171830994](https://github.com/Flux-web3/TickScalper/actions/runs/48069014824/artifacts/16171830994), source commit `982ad369b8d4c73e19dfa7ffb1736d3c754610ea`.
- MetaEditor/MT5 5.0.0.6380; 7/7 native targets compiled with 0 errors / 0 warnings. Automated suites: E1/E2 82, STR-01 candidate 10, integrated DEMO 46, dual-strategy 12, offline licence issuer 5 — **155 passed**. Windows CryptoAPI signature interop passed.
- Dual EA SHA-256: `6A2503017EFF2ACBCE7249C7960C1ED68C1B4D79D1F5D21F2E058174B95695B1`. ZIP artifact SHA-256: `757d7e5425342a94586da38d0efe3040090050f3cedd8494289c7899dbb40c48`.
- The saved account-risk policy now retains its original reference equity across restarts; both chart instances synchronise to that saved value. Strategy cooldown timestamps are recovered from the durable ledger, and STR-02 waits for a new closed M1 bar after attach/restart. Shared-policy synchronisation checks the common files at most once per server second; the governor still validates the exact policy before each new reservation. Offline licence clock rollback protection now persists and verifies a monotonic watermark.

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