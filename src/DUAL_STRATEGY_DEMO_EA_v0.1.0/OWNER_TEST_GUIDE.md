# Dual Strategy DEMO EA — owner test guide

## Before you start
Use a dedicated Tickmill-Demo hedging account. Close unrelated positions and pending orders. The EA refuses LIVE, non-Tickmill servers, netting accounts and Strategy Tester.

The EA's master trading switch is OFF by default. The two strategies are separately enabled, but entries remain blocked until you confirm the risk inputs, confirm the cost model and enable master trading.

## Install
1. In MT5, choose **File → Open Data Folder**.
2. Open **MQL5 → Experts → TickScalper**.
3. Copy `DualStrategyDemoEA.ex5` from the build package into that folder.
4. In Navigator, right-click Expert Advisors and choose Refresh.
5. Attach the EA to the exact EURUSD Market Watch symbol. Attach a second instance to the exact XAUUSD Market Watch symbol.
6. Keep the shared risk and cost inputs identical on both charts. Use different Run IDs for each chart.

## Inputs to check
- Keep **InpEnableSTR01 = true** and **InpEnableSTR02 = true** for the combined test. Each can be disabled without disabling the other.
- Use different Magic Numbers for STR-01 and STR-02. The defaults are already different; keep them different.
- Keep **InpRequestedVolumeLots = 0.01** for the first run.
- Check the Tickmill account currency, commission, swap and likely slippage. Enter conservative values in the four `...ReservePerLot` inputs. These are account-currency amounts per lot, not percentages.
- Review the per-trade and account risk percentages. The EA hard caps order volume at 0.01 lots and account margin use at 4% of equity.
- For STR-02, set the session start/end using **Tickmill broker-server time**, not your PC clock.
- The STR-01 and STR-02 thresholds, ATR stops/targets, session window and cooldowns are provisional. Record any changes in your test notes.

When all risk and cost values are checked, set **InpRiskInputsConfirmed = true** and **InpCostModelConfirmed = true**. Then turn MT5 **Algo Trading ON**, and set **InpEnableMasterTrading = true** on both chart instances. The EA independently checks terminal/account permissions before sending orders.

## Test sequence
1. Run STR-01 alone on EURUSD: set STR-02 off. Record entries, server-side SL/TP, exits and logs.
2. Run STR-02 alone on EURUSD: set STR-01 off. Record the same evidence.
3. Enable both on EURUSD. Confirm each trade uses its own Magic Number and one strategy never closes the other's position.
4. Repeat the three tests on XAUUSD.
5. Finally run both chart instances together (EURUSD + XAUUSD). The shared risk governor must enforce the combined four-position, total-risk, daily-loss and margin limits.

The EA may refuse trades when the spread, quote age, session, tick momentum, ATR, broker stop distance, account risk or execution mode fails a check. A refusal is evidence; do not loosen risk limits just to force a trade.

## Check and send results
- Open the MT5 **Experts** tab and save the full log for each run.
- In MT5 choose **File → Open Data Folder → MQL5 → Files → TickScalper → SharedRisk** only for diagnosis; do not edit or delete the ledger, policy, lock, kill or halt files manually.
- Record exact symbol, account type (hedging), terminal build, input settings, Run ID, Magic Numbers, each entry/exit ticket, fill price, SL/TP, commission, swap, fees, slippage and final account/position state.
- Save a screenshot of the chart and the Experts log. Hide account login and personal information before sharing.
- At the end, verify each strategy's positions are either closed or still protected by server-side SL/TP. Do not remove the EA while it has an unresolved execution/close state.

## Stop conditions
Stop the test and contact the project owner if you see `UNKNOWN`, `MANUAL_INTERVENTION`, a persistent risk HALT, a missing protective stop, an ownership mismatch or a trade you cannot reconcile. Never retry an order whose outcome is uncertain.

This is an owner DEMO test build only. It is not approved for LIVE trading or community distribution. Forward-test performance does not prove profitability.
