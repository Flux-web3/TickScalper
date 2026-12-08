# Dual Strategy DEMO EA — owner trading test guide

## Current stage

**Controlled algorithmic trading tests on Tickmill-Demo.** The previous no-trade startup check is not a separate acceptance stage. This EA can place real broker DEMO orders when the required permissions and inputs are enabled. It must never be used on a LIVE account.

Use [CI run 48069014824](https://github.com/Flux-web3/TickScalper/actions/runs/48069014824) and [artifact 16171830994](https://github.com/Flux-web3/TickScalper/actions/runs/48069014824/artifacts/16171830994), built from source commit `982ad369b8d4c73e19dfa7ffb1736d3c754610ea`. Dual EA SHA-256: `6A2503017EFF2ACBCE7249C7960C1ED68C1B4D79D1F5D21F2E058174B95695B1`. Do not use artifact 16089670739 or any earlier EX5.

## 1. Account and terminal

Use one dedicated **Tickmill-Demo hedging account** in one MT5 terminal. The EA rejects LIVE accounts, non-Tickmill servers, netting accounts and Strategy Tester.

Use the exact EURUSD and XAUUSD Market Watch symbols, including any suffix. Start with no unrelated open positions or pending orders. Both chart instances must be connected to the same account and terminal.

## 2. Install

1. Download and extract the latest successful PR #19 native-build artifact.
2. Copy DualStrategyEA/DualStrategyDemoEA.ex5 to the terminal's MQL5/Experts/TickScalper/ folder.
3. Refresh **Navigator → Expert Advisors**.
4. Attach one EA instance to the exact EURUSD chart and one to the exact XAUUSD chart.

Do not install an older EX5 from a previous build.

## 3. Set the daily-loss limit

On **both** chart instances, set:

| EA input | Setting |
|---|---|
| InpDailyLossLimitPercent | **10.00** by default; editable to any value above 0 and up to 10.00 |
| InpEnableMasterTrading | OFF while binding or changing the saved policy |
| InpRiskInputsConfirmed | OFF until risk settings are checked |
| InpCostModelConfirmed | OFF until broker-specific costs are entered |
| InpTradingStartServerTime | 0 while master trading is OFF |
| InpRebindRiskPolicyConfirmation | Blank except during the one-time rebind described below |

The EA shows the selected percentage, saved reference equity and account-currency threshold in the Experts log. The reference equity and cash amount stay fixed across restarts and do not automatically reset at broker-day change. Both chart instances synchronise to the same saved account-wide reference. Shared risk-policy file synchronisation is checked at most once per server second; the execution governor still validates the exact policy at each new reservation.

### Rebind the saved policy to 10%

The current shared risk policy may still contain the old 2% threshold. Changing the input alone will then cause a policy mismatch and block new entries. To update it:

1. Make sure the account is flat: no open positions, no pending orders and no active EA reservations. Do not manually edit or delete anything under Common Files.
2. Keep MT5's global **Algo Trading** button OFF. Keep master trading OFF on both charts.
3. Set InpDailyLossLimitPercent=10.00 and make all shared risk and cost inputs identical on both chart instances.
4. On the first chart only, enter this exact text in InpRebindRiskPolicyConfirmation: **REBIND_STR1_ACCOUNT_RISK_POLICY**.
5. Reinitialise that chart and check **Toolbox → Experts** for a successful READY message and the logged 10.00% daily-loss value. Stop if the log says rebind refused or initialization failed.
6. On the second chart, leave the rebind field blank. Confirm it uses the same 10.00% limit and identical shared inputs.
7. Clear the rebind field on the first chart as well. Do not leave the confirmation token in either saved chart configuration.

The rebind is refused while positions, pending orders or active reservations exist, and requires master trading OFF. Any later change to the daily-loss percentage requires the same flat-account rebind process. Do not use rebind to reset a loss limit during an active test.

## 4. Configure actual DEMO trading

Before enabling trading, check these settings on both charts:

| Input | Setting |
|---|---|
| InpEnableMasterTrading | ON for the test |
| InpEnableSTR01 / InpEnableSTR02 | Match the current test stage on both charts |
| InpRunId | Unique value per chart; max 40 characters |
| InpSTR01MagicNumber | Keep default 8600101 on both charts |
| InpSTR02MagicNumber | Keep default 8600201 on both charts |
| InpRequestedVolumeLots | Do not exceed the built-in 0.01-lot cap |
| InpDailyLossLimitPercent | 10.00 or the chosen value, identical on both charts |
| InpRiskInputsConfirmed | ON only after reviewing the risk inputs |
| InpCostModelConfirmed | ON only after entering and checking realistic cost estimates |
| InpTradingStartServerTime | Same Tickmill server time on both charts, at least 2 minutes in the future |
| InpRebindRiskPolicyConfirmation | Blank |

Keep the shared risk, spread, quote-age and cost inputs identical on both charts. Existing controls remain in force: 0.01 lots maximum per entry, 4% maximum margin use and four open positions maximum. The current per-strategy risk defaults remain 0.25% each, with a 1.00% combined open-risk limit. The 10% daily-loss limit is a hard stop, not a trading target.

The commission, swap, slippage and other-fee reserves start at zero. Look up the actual account's costs and enter realistic or conservative estimates before confirming the cost model. Do not assume costs are zero.

## 5. Enable MT5 algorithmic trading

Orders require **all** of the following:

1. InpEnableMasterTrading=true on both chart instances.
2. The EA's **Allow Algo Trading** checkbox is checked in the properties of both instances.
3. MT5's global **Algo Trading** toolbar button is ON.
4. Both risk and cost confirmations are enabled after review.
5. The common future server start time has been reached.
6. The Tickmill-Demo, hedging, quote, spread, risk, margin and protective-stop checks pass.

Prepare both charts first while the global MT5 Algo Trading button is still OFF. Once both charts show the correct settings and are ready, turn the global button ON. This prevents one chart from starting before the other is configured.

## 6. Actual order-test sequence

Run the strategies separately first, using both chart instances for each stage:

1. **STR-01 only:** STR-01 ON and STR-02 OFF on both charts. Test its natural EURUSD and XAUUSD signals, entries, SL/TP, position ownership, closes and history.
2. **STR-02 only:** STR-01 OFF and STR-02 ON on both charts. Repeat the same checks.
3. **Combined:** both strategies ON on both charts. Confirm separate Magic Number ownership and shared account-wide risk limits.

After attaching or restarting a chart, STR-02 waits for the next newly completed M1 candle before creating a signal. Its previous cooldown time is restored from the shared ledger.

Do not force a signal or manually place a substitute order. The EA should act only when its normal strategy conditions are met. Record periods with no qualifying signal as “no signal”; they are not evidence of successful or failed execution.

## 7. Other checks run alongside

Do not hold up the actual DEMO execution stage for a separate no-trade startup test. Run CI/source regression, daily-loss ledger review, execution/recovery checks and strategy-data analysis alongside the order tests.

Check that deposits/credits do not offset trading losses; commissions, swaps, fees and trading results are counted; open losses count while floating profits cannot offset realised losses; corrections/cancelled/unsupported history fail closed; overnight/older positions are handled conservatively; and saved reference equity and strategy cooldowns survive an EA/terminal restart. Also check partial/uncertain execution, duplicate prevention, broker-side SL/TP, independent strategy ownership, restart recovery, position limits and final flat-history reconciliation.

Do not deliberately lose 10% of the DEMO account just to test the stop. Use automated fixtures and ledger review for threshold edge cases; observe the real account halt if it is naturally reached. A critical risk, stop, ownership, ledger or reconciliation defect pauses new entries immediately.

## 8. Evidence and stop conditions

For every run, save the full Experts log, EA .set files, chart and Inputs screenshots, exact symbol, MT5 build, Run IDs, date/time, source commit and EX5 SHA-256. For each actual trade, also record order/deal/position IDs, requested and filled volume, prices, timestamps, broker-side SL/TP, commission, swap, fees, slippage and final position state.

Keep original logs private and redact account numbers and personal details from shared copies. Never share passwords or investor passwords. Stop on UNKNOWN, MANUAL_INTERVENTION, persistent HALT, a missing protective stop, stale quote, ownership mismatch or unreconciled trade. Never retry an order with an uncertain result. Keep the EA and Algo Trading enabled while EA-owned positions or close operations remain unresolved.

**Private Tickmill-Demo only. LIVE use, community distribution, community order testing and profitability claims are not approved.**