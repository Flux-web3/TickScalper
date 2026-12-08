# TickScalper — current testing protocol

**Status:** 8 December 2026  
**Stage:** controlled owner DEMO algorithmic trading  
**Account:** dedicated Tickmill-Demo hedging account  
**Symbols:** exact EURUSD and XAUUSD Market Watch symbols

## 1. Verified build

- [CI run 48093205537](https://github.com/Flux-web3/TickScalper/actions/runs/48093205537)
- [Artifact 16181154668](https://github.com/Flux-web3/TickScalper/actions/runs/48093205537/artifacts/16181154668)
- Source commit: `a2bbb16b11441bc39e137899951f8f5066cc9b06`
- MetaEditor/MT5 5.0.0.6380; 7/7 targets compiled with zero errors and warnings.
- Automated suites: E1/E2 82, candidate 10, integrated DEMO 46, dual-strategy 18, licence issuer 5 — **161 passed**.
- Windows CryptoAPI signature interop passed.
- Package manifest: 58/58 files independently matched their recorded SHA-256 and byte counts.
- Dual EA SHA-256: `3B8EA26D4713F9BB02C8BC7F0BBC93E3A59975ED421530EAD58AFB0D42B30EA7`.

Native compilation and automated tests are necessary, but they do not prove broker execution, live risk behaviour or profitability.

## 2. Owner setup

1. Use one dedicated Tickmill-Demo **hedging** account in one MT5 terminal. Start flat: no unrelated positions or pending orders.
2. Attach one EA instance to EURUSD and one to XAUUSD. Both must use the same account and terminal.
3. Use the exact broker Market Watch symbols, including any suffix.
4. Install `DualStrategyEA/DualStrategyDemoEA.ex5` in `MQL5/Experts/TickScalper/`.
5. Keep the main trading switch OFF while configuring both charts.

The separate no-trade startup acceptance stage is skipped. After setup, proceed to actual DEMO order testing.

## 3. Normal Inputs tab

| Input | Meaning | Default / rule |
|---|---|---|
| `InpAllowDemoTrading` | Main DEMO trading switch | OFF until ready; set ON on both charts |
| `InpEnableSTR01` | Enable STR-01 | ON |
| `InpEnableSTR02` | Enable STR-02 | ON |
| `InpEntryVolumeLots` | Requested lots per entry | 0.01; hard cap 0.01 |
| `InpRiskPerTradePercent` | Maximum planned loss per trade | 0.25% of saved account reference |
| `InpDailyLossLimitPercent` | Daily-loss stop | 10.00%; editable above 0 and up to 10% |
| `InpMaxMarginUsePercent` | Maximum margin use | 4%; hard cap |
| `InpMaxOpenPositions` | Maximum EA-owned positions | 4; hard cap |
| `InpBrokerCostsReviewed` | Confirm costs have been checked | OFF until reviewed |
| `InpTradingCostReservePerLot` | Combined extra commission/swap/fees/slippage per 1.00 lot, in account currency | 0.00; zero only when confirmed |
| `InpResetRiskReferenceToCurrentEquity` | One-time risk reference reset | Normally OFF |

Both charts must have identical shared risk and cost settings. The strategy thresholds and internal IDs are hidden; do not edit them outside a reviewed source change.

### If the 0.01-lot minimum is too risky

The EA estimates the loss for the broker's minimum lot at the proposed stop. If that loss plus the cost reserve exceeds the configured per-trade allowance, it skips the entry and displays both amounts. It will not increase the lot or raise your risk automatically. At a $100 saved reference, 0.25% is $0.25 per trade; a minimum-lot trade may exceed that amount depending on the symbol and stop distance.

### Changing a saved risk policy

Changing the daily-loss percentage or another saved shared risk/cost setting requires a rebind:

1. Ensure the account is flat, with no pending orders or active EA reservations.
2. Turn OFF MT5's global Algo Trading button and set `InpAllowDemoTrading=false` on both charts.
3. Set the same desired risk and cost values on both charts.
4. On the first chart only, set `InpResetRiskReferenceToCurrentEquity=true` and reinitialise that chart.
5. Check Toolbox → Experts for a successful rebind and READY messages.
6. Set the reset checkbox back to false on the first chart. Leave it false on the second chart.

Rebinding is refused unless master trading is OFF and the account has no open positions, orders or active reservations. Never edit or delete the risk files under MT5 Common Files manually.

The daily-loss percentage is converted to a fixed cash threshold when the policy is bound. The saved reference equity and cash amount persist across restarts; they do not automatically reset at broker-day rollover.

## 4. Enable algorithmic trading

Orders require **all** of the following:

1. `InpAllowDemoTrading=true` on both charts.
2. **Allow Algo Trading** checked in the EA properties on both charts.
3. MT5's global **Algo Trading** toolbar button ON.
4. Broker cost estimates entered and `InpBrokerCostsReviewed=true`.
5. Tickmill-Demo, hedging, quote, spread, risk, margin and protective-stop checks pass.

There is no manual start-time input in this build. The EA becomes eligible to trade when permissions and safety checks pass. Configure both charts while global Algo Trading is OFF. Confirm the settings on both charts, then enable the master switch on both and turn the global button ON.

The on-chart status panel shows the three trading permissions, strategy signals, saved reference, daily cash threshold, cost review, EA-owned positions and current entry-block reason.

## 5. DEMO execution sequence

Run these stages with both EURUSD and XAUUSD chart instances:

1. **STR-01 alone:** STR-01 ON and STR-02 OFF on both charts. Observe natural signals, entries, broker-side SL/TP, ownership, exits and final history.
2. **STR-02 alone:** STR-01 OFF and STR-02 ON on both charts. Repeat the checks.
3. **Both together:** both strategies ON on both charts. Verify separate Magic Number ownership and shared account risk limits.

Do not force entries, manually duplicate orders or retry orders with uncertain outcomes. A period without a qualifying strategy signal is recorded as “no signal”, not a failed order test.

After attach or restart, STR-02 waits for the next newly completed M1 bar. It does not act on a candle that closed before attachment. Previous strategy cooldown times are restored from the shared ledger.

## 6. Safety and evidence checks

Run these alongside DEMO execution:

- Daily-loss accounting: trading results and costs included; deposits/credits excluded; negative floating PnL counted; floating gains do not offset realised losses; overnight positions and broker-day rollover handled.
- Corrected/cancelled or unsupported deal history must stop new entries safely.
- Order checks, uncertain/partial results, duplicate prevention, broker-side SL/TP, and order/deal/position reconciliation.
- Independent strategy ownership, exits, restart recovery, shared exposure, margin and position caps.
- EURUSD/XAUUSD data quality, realistic costs, chronological replay and strategy calibration.

Do not deliberately lose 10% to test the daily stop. Use automated fixtures and ledger review for edge cases.

Save both chart logs and `.set` files, Inputs/chart screenshots, exact symbols, MT5 build, Run IDs, timestamp, source commit and EX5 hash. For every order, record order/deal/position IDs, requested and filled lots, prices, timestamps, SL/TP, costs, slippage and final state. Keep account numbers and personal details private.

Stop new entries on UNKNOWN, MANUAL_INTERVENTION, persistent HALT, missing protective stop, stale quote, ownership mismatch or unreconciled trade. Never retry an order with an uncertain result. Keep EA management running while its positions or close operations remain unresolved.

## 7. Release boundary

PR #19 remains open, draft and unmerged. DEMO broker-terminal fills and lifecycle checks remain outstanding until performed on the owner's Tickmill-Demo terminal. No LIVE execution, community distribution, 48-hour pilot or profitability claim is approved.
