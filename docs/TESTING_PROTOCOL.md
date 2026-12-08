# TickScalper — current testing protocol

**Stage:** controlled owner DEMO algorithmic trading  
**Account:** dedicated Tickmill-Demo hedging account  
**Symbols:** exact EURUSD and XAUUSD Market Watch symbols  
**PR:** #19 remains open, draft and unmerged

## 1. Build verification

The prior native build and automated suites are superseded by the current editable-limits source changes. Do not install an older artifact for the next DEMO run. Use the workflow result attached to the latest source commit and verify its package manifest and EX5 hash before installation.

A successful compile and automated tests do not prove broker order fills, runtime account-risk behaviour or profitability.

## 2. Remove old EA instances before installing

The latest owner log contained both **TickScalper-DualStrategyDemoEA** and **DualStrategyDemoEA**. The old program remained active on XAUUSD H1 while the newer program ran on M1 charts. Remove every old instance from all charts before installing the new build. Do not run two versions together.

1. Use one Tickmill-Demo hedging account in one MT5 terminal.
2. Ensure the account is flat and all previous EA orders, positions and reservations are reconciled.
3. Remove the old EA from every chart, including any extra XAUUSD H1 chart.
4. Install the new DualStrategyDemoEA.ex5 under MQL5/Experts/TickScalper/.
5. Refresh Navigator → Expert Advisors.
6. Attach the new EA once to EURUSD and once to XAUUSD, both in the same terminal/account.

## 3. Editable Inputs and broker limits

The main Inputs tab is grouped into Basic Trading, Total Account Risk Limits, Broker Execution Checks, STR-01 Settings, STR-02 Settings and One-time Risk Policy Maintenance.

| Control | Default | Behaviour |
|---|---:|---|
| Requested Entry Volume | 0.01 lots | Editable; 0.01 is only the default. The actual broker minimum, maximum and step are checked. |
| Risk per Trade | 0.25% | Editable cash-risk allowance for one trade. |
| Daily Loss Limit | 10.00% | Editable daily account loss stop; no EA-specific 10% ceiling. |
| Maximum Margin Use | 4.00% | Editable; broker available margin still applies. |
| Maximum Open Positions | 4 | Editable account-wide count; includes manual/other-EA positions and active reservations. |
| Maximum Total Open Risk | 1.00% | Editable combined stop-loss risk across all account positions and active reservations. |
| Maximum Risk per Symbol | 0.75% | Editable combined account risk for one symbol, including external positions. |
| Maximum Risk per Strategy | 0.75% | Editable combined risk for one strategy. |
| Maximum Spread / Entry Deviation / Quote Age | 50 points / 5 points / 3 seconds | All editable. Spread gates entries; configured deviation is used on entry and close requests. |
| Strategy thresholds | grouped in Inputs | Signal thresholds, lookbacks, the STR-01 ATR period, cooldowns, stop/target distances and holding times are editable. |

No user-selected lot is automatically lowered. The EA checks the exact requested volume against the broker's min/max/step, estimates loss at the proposed stop and checks per-trade risk, combined risk and margin. An unsupported or unaffordable size is declined with a reason.

At the previous saved reference equity of $100, the default 0.25% per-trade allowance is $0.25. The previous log estimated the risk of 0.01 lots at about $3–$4 on XAUUSD and about $0.40 on EURUSD, depending on the stop. A 0.05-lot request therefore needs a risk budget and margin that can accommodate its actual stop distance; changing the lot alone is not sufficient.

## 4. Applying shared risk settings

The account risk policy binds the lot size, trade-risk percentage, daily-loss percentage, margin percentage, position count, total/symbol/strategy open-risk limits, cost reserve and entry-deviation setting. The margin ceiling uses the saved equity reference. Open-position count, total risk and per-symbol risk are account-wide; external positions count and contribute. Strategy-specific risk is attributed from the EA reservation ledger.

To change any of these shared values:

1. Account must be flat: no open positions, pending orders or active EA reservations.
2. Turn OFF MT5 global Algo Trading and set Allow DEMO Trading OFF on both charts.
3. Set the same shared values on both charts.
4. On one chart only, turn ON **Apply Updated Risk Settings** and reinitialise the EA.
5. Confirm **RISK POLICY APPLIED** in Toolbox → Experts.
6. Turn the apply checkbox back OFF and reinitialise that chart.
7. Reinitialise the second chart with the same shared values and one-time checkboxes OFF.

This preserves the saved equity reference. **Reset Risk Reference to Current Equity** is a separate optional one-time action that also changes the reference baseline. It has the same flat-account and master-OFF requirements.

Do not update shared risk settings while positions are open. Never delete or edit files under MT5 Common Files manually.

### Daily-loss and emergency-halt distinction

The daily-loss threshold is calculated against the saved equity reference. Its P&L window uses the broker-server calendar day. The threshold is checked both when a trade is admitted and again immediately before OrderSend. Reaching it blocks new entries for the remainder of the day and is re-evaluated after broker-day rollover. If it is crossed only after an accepted order, that already-protected position is reconciled and managed normally; the daily stop does not convert that event into a persistent emergency HALT or close the position.

A persistent emergency HALT is separate. It is used for serious execution/reconciliation failures, not a daily threshold crossed after an order has already been accepted. A failed pre-send validation must release an unused RESERVED row only after the adapter verifies that no matching live position/order exists; otherwise it retains the reservation for manual reconciliation. Clear it only after the cause is resolved, the account is flat, no pending orders remain and every EA reservation is RELEASED. With global Algo Trading and both EA master switches OFF, use **Clear Persistent Emergency Halt** on one chart only. Confirm success, turn the checkbox OFF and reinitialise both charts. Never delete .kill/.halt files manually.

## 5. Algorithmic trading permissions

All of the following must pass before an order can be submitted:

1. Allow DEMO Trading ON in Inputs on both charts.
2. Allow Algo Trading checked in the EA properties on both charts.
3. MT5 global Algo Trading toolbar button ON.
4. Broker Costs Reviewed ON after the actual cost reserve is checked and entered.
5. Tickmill-Demo account, hedging mode, valid quote, spread, stop, risk, margin and shared policy checks pass.

There is no manual start-time input. The EA becomes eligible when permissions and safety checks pass. The entry spread ceiling does not block exits: a risk-reducing close still requires a fresh quote, permissions and FOK, but is not rejected merely because the entry spread threshold has been exceeded.

The chart status panel shows the account/server, symbol, strategies, all three trading permissions, requested lots, per-trade cash allowance, daily cash threshold, open-risk limits, margin ceiling, cost review, signals, owned positions and current block reason. On attach, check **BROKER SYMBOL PREFLIGHT** in the Experts log. Entry requires price-bounded Request/Instant execution and FOK; Market/Exchange entry execution is intentionally blocked because a pre-fill entry-deviation limit cannot be guaranteed.

## 6. Controlled DEMO test sequence

Run with one EURUSD and one XAUUSD chart:

1. **STR-01 alone:** STR-01 ON and STR-02 OFF on both charts. Observe natural entries, requested and filled size, broker-side SL/TP, Magic Number ownership, exits and history.
2. **STR-02 alone:** STR-01 OFF and STR-02 ON on both charts. Repeat.
3. **Both together:** both strategies ON on both charts. Verify separate position ownership and shared account limits.

Do not force trades, place duplicate manual orders or retry an uncertain request. No qualifying signal is recorded as **no signal**, not as a failed order. STR-02 waits for the next newly completed M1 candle after attach/restart.

## 7. Evidence and safety

Run these checks alongside the trading sequence:

- Broker order-check and submission result; record order, deal and position IDs.
- Exact requested lots versus filled lots, fill price, SL/TP, costs and slippage.
- Broker-side protection, ownership and independent exits.
- Restart recovery, reservations, ledger reconciliation and duplicate prevention.
- Daily-loss accounting, deposits/credits exclusions and broker-day rollover.
- Total/symbol/strategy risk, margin and max-position limits.

Do not deliberately lose the configured daily limit to test it. Use automated fixtures and ledger review for boundary cases.

Save both chart Experts logs, both .set files, Inputs/chart screenshots, exact symbols, MT5 build, timestamps, source commit and EX5 SHA-256. Redact account numbers before sharing logs.

Stop new entries on UNKNOWN, MANUAL_INTERVENTION, persistent HALT, missing protective stop, stale quote, ownership mismatch or unreconciled trade. Any pending account order or unprotected/unmeasurable existing position blocks new entries; this account-wide restriction remains intentional until that exposure can be measured safely. Never retry an order with an uncertain result. Keep the EA attached while its positions or unresolved trade operations remain open.

**Release boundary:** broker-terminal fills and lifecycle checks remain outstanding until verified on the owner's Tickmill-Demo terminal. No LIVE execution, community distribution or profitability claim is approved.
