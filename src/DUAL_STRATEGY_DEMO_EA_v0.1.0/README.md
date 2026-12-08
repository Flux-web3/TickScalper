# TickScalper Dual Strategy DEMO EA v0.1.0

Private owner-test EA for MetaTrader 5. It contains two independently switchable strategies:

- **STR-01:** tick momentum.
- **STR-02:** session-conditioned momentum using M1 data.

Each strategy has its own Magic Number, cooldown and trade ownership. Both use the shared E1/E2 account-risk and order-handling code.

## Current status

The current stage is controlled algorithmic execution testing on a dedicated Tickmill-Demo hedging account. The former no-trade startup check is not a separate acceptance gate. See the [owner trading test guide](OWNER_TEST_GUIDE.md).

The default daily-loss input is **10.00%** and is editable in the EA Inputs (greater than 0 and up to 10.00%). The percentage becomes a fixed account-currency threshold when the shared risk policy is bound. Changing a saved value requires an explicit rebind while the account is flat and has no pending orders or active reservations.

## Build

Use only the latest successful native-build artifact compiled from the updated PR #19 head. Artifact 16089670739 contains the old 2% default and is superseded. Check the current workflow run, manifest, source commit and EX5 SHA-256 before installation.

A successful compile and source-policy suite do not prove broker execution or strategy profitability.

## Account and safety limits

- Tickmill-Demo account only; LIVE is rejected.
- Hedging account only; Strategy Tester is rejected.
- One MT5 terminal/account with separate EURUSD and XAUUSD chart instances.
- Both strategies have independent Magic Numbers and trade ownership.
- Maximum requested volume: 0.01 lots per entry.
- Maximum margin use: 4% of equity.
- Maximum open positions: four.
- Current per-strategy risk defaults: 0.25% each; total open risk default: 1.00%.
- Daily loss limit default: 10.00%, editable up to 10.00%.

Trading requires the EA master switch, the per-instance **Allow Algo Trading** option, MT5's global **Algo Trading** permission, risk/cost confirmations and the common future server start time. All shared risk and cost inputs must match across both chart instances.

Cost reserves start at zero and must be populated with realistic account-specific values before the cost model is confirmed. The daily-loss calculation excludes external cash movements, includes trading results and costs, adds only negative floating PnL, and fails closed on corrected/cancelled or unsupported deal history. The fixed cash threshold is set from equity when the risk policy is bound; it does not automatically reset at broker-day rollover.

## Tests in progress

Test STR-01 alone, STR-02 alone, then both together on EURUSD and XAUUSD. Run daily-loss accounting, order execution, broker-side SL/TP, ownership, restart/recovery, risk-limit and strategy-data checks alongside those DEMO trade tests. Any critical safety or reconciliation failure pauses new entries.

No LIVE use, community distribution or profitability claim is approved.